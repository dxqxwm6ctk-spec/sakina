#!/usr/bin/env bash
# Builds the Flutter iOS app, archives it with Xcode cloud signing (App Store Connect API key,
# no certificates or profiles to manage) and uploads it to App Store Connect.
# Shared by .github/workflows/testflight.yml and .github/workflows/appstore.yml.
#
# Run from the Flutter project folder (sakina/).
# Env: TEAM_ID, ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 (contents of the .p8)
#      BUNDLE_ID   optional, replaces app.alhasan.sakina (App Group follows: group.<bundle id>)
#      BUILD_NAME  optional, version shown in the store (default: pubspec version)
# Writes BUILD_NAME and BUILD_NUMBER to $GITHUB_ENV for later steps.
set -euo pipefail

for v in TEAM_ID ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_P8; do
  [ -n "${!v:-}" ] || { echo "::error::Missing secret for $v (see the header of the workflow file)"; exit 1; }
done

# Pasted secrets often carry a stray space or line break.
TEAM_ID=$(printf '%s' "$TEAM_ID" | tr -d '[:space:]')
ASC_KEY_ID=$(printf '%s' "$ASC_KEY_ID" | tr -d '[:space:]')
ASC_ISSUER_ID=$(printf '%s' "$ASC_ISSUER_ID" | tr -d '[:space:]')
[[ "$TEAM_ID" =~ ^[A-Z0-9]{10}$ ]] || {
  echo "::error::APPLE_TEAM_ID must be the 10-character Team ID (developer.apple.com → Membership), got ${#TEAM_ID} characters"; exit 1; }
[[ "$ASC_KEY_ID" =~ ^[A-Z0-9]{10}$ ]] || {
  echo "::error::ASC_KEY_ID must be the 10-character Key ID, got ${#ASC_KEY_ID} characters"; exit 1; }

# --- bundle ID -------------------------------------------------------------------------
if [ -n "${BUNDLE_ID:-}" ] && [ "$BUNDLE_ID" != "app.alhasan.sakina" ]; then
  echo "Using bundle ID $BUNDLE_ID"
  sed -i '' "s/app\.alhasan\.sakina/${BUNDLE_ID}/g" ios/Runner.xcodeproj/project.pbxproj
  for f in ios/Runner/Runner.entitlements ios/SakinaWidgets/SakinaWidgets.entitlements \
           ios/SakinaWidgets/SakinaWidgets.swift lib/services/widgets_sync.dart; do
    sed -i '' "s/group\.app\.alhasan\.sakina/group.${BUNDLE_ID}/g" "$f"
  done
fi

# --- version -----------------------------------------------------------------------------
NAME="${BUILD_NAME:-}"
if [ -z "$NAME" ] && [[ "${GITHUB_REF:-}" == refs/tags/v* ]]; then NAME="${GITHUB_REF#refs/tags/v}"; fi
if [ -z "$NAME" ]; then NAME=$(grep '^version:' pubspec.yaml | sed 's/version: *//; s/+.*//'); fi
# Build numbers must only go up, across both workflows: a UTC timestamp always does.
NUMBER=$(date -u +%Y%m%d.%H%M)
echo "BUILD_NAME=$NAME" >> "$GITHUB_ENV"
echo "BUILD_NUMBER=$NUMBER" >> "$GITHUB_ENV"
echo "Version $NAME ($NUMBER)"

# --- Flutter: compile Dart, write version, pod install (signing happens in xcodebuild) ----
flutter pub get
# --no-codesign: Flutter must not look for local certificates; xcodebuild signs below.
flutter build ios --release --config-only --no-codesign --build-name="$NAME" --build-number="$NUMBER"

# --- archive, sign, upload -----------------------------------------------------------------
KEY_DIR="$RUNNER_TEMP/asc-keys"
mkdir -p "$KEY_DIR"
trap 'rm -rf "$KEY_DIR"' EXIT
printf '%s\n' "$ASC_KEY_P8" > "$KEY_DIR/AuthKey.p8"
AUTH=(-allowProvisioningUpdates
      -authenticationKeyPath "$KEY_DIR/AuthKey.p8"
      -authenticationKeyID "$ASC_KEY_ID"
      -authenticationKeyIssuerID "$ASC_ISSUER_ID")
ARCHIVE="$RUNNER_TEMP/Runner.xcarchive"

# Each run's fresh machine makes Xcode create a new development certificate; clear the
# earlier throwaway ones first so the account's certificate limit is never reached.
echo "::group::Revoke throwaway development certificates"
python3 ci/revoke_api_dev_certs.py "$KEY_DIR/AuthKey.p8" "$ASC_KEY_ID" "$ASC_ISSUER_ID" \
  || echo "::warning::Could not clean up the development certificates; signing may fail if the limit is reached"
echo "::endgroup::"

echo "::group::Archive"
xcodebuild archive \
  -workspace ios/Runner.xcworkspace -scheme Runner -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" \
  "${AUTH[@]}" DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_STYLE=Automatic \
  | tee "$RUNNER_TEMP/archive.log" | grep -E "error:|ARCHIVE (SUCCEEDED|FAILED)" || true
echo "::endgroup::"
test -d "$ARCHIVE/Products/Applications/Runner.app" || { tail -80 "$RUNNER_TEMP/archive.log"; exit 1; }

# What the app is made of: the App Store's cellular limit (200 MB) is on the
# compressed download, so each part is shown as is and zipped.
echo "::group::App size"
APP="$ARCHIVE/Products/Applications/Runner.app"
part() { local z; z=$( (cd "$(dirname "$1")" && zip -qr -9 - "$(basename "$1")") | wc -c); printf "%8.1f MB  %8.1f MB zipped  %s\n" "$(du -sk "$1" | awk '{print $1/1024}')" "$(echo "$z/1048576" | bc -l)" "${1#$APP/}"; }
{
  echo "   size     compressed  part"
  part "$APP"
  for f in "$APP"/Frameworks/* "$APP/Runner" "$APP"/PlugIns/* "$APP/Frameworks/App.framework/flutter_assets"/assets/*; do [ -e "$f" ] && part "$f"; done
} | tee "$RUNNER_TEMP/size.txt"
echo "::endgroup::"
{ echo '### App size'; echo '```'; cat "$RUNNER_TEMP/size.txt"; echo '```'; } >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
if [ "${SIZE_ONLY:-false}" = true ]; then echo "Size report only: not uploaded."; exit 0; fi

cat > "$RUNNER_TEMP/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>${TEAM_ID}</string>
  <key>signingStyle</key><string>automatic</string>
  <key>uploadSymbols</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
EOF

echo "::group::Export & upload"
xcodebuild -exportArchive -archivePath "$ARCHIVE" \
  -exportOptionsPlist "$RUNNER_TEMP/ExportOptions.plist" \
  -exportPath "$RUNNER_TEMP/export" "${AUTH[@]}"
echo "::endgroup::"
echo "Uploaded مصحف يقين $NAME ($NUMBER) to App Store Connect."
