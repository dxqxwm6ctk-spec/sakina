"""App Store Connect preflight: registers the Bundle ID if missing and checks the app record exists.

Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8 (contents of AuthKey_XXXX.p8), BUNDLE_ID, APP_NAME
"""
import os
import sys
import time

import jwt
import requests

API = "https://api.appstoreconnect.apple.com/v1"


def token() -> str:
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"},
        os.environ["ASC_KEY_P8"],
        algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"},
    )


def main() -> int:
    bundle_id = os.environ.get("BUNDLE_ID") or "app.alhasan.sakina"
    app_name = os.environ.get("APP_NAME", bundle_id)
    h = {"Authorization": f"Bearer {token()}", "Content-Type": "application/json"}

    r = requests.get(f"{API}/bundleIds", headers=h, params={"filter[identifier]": bundle_id})
    r.raise_for_status()
    exact = [b for b in r.json()["data"] if b["attributes"]["identifier"] == bundle_id]
    if exact:
        print(f"Bundle ID {bundle_id} already registered.")
    else:
        body = {"data": {"type": "bundleIds", "attributes": {
            "identifier": bundle_id, "name": app_name.replace("-", " "), "platform": "IOS"}}}
        r = requests.post(f"{API}/bundleIds", headers=h, json=body)
        if r.status_code >= 300:
            print(f"::error::Could not register Bundle ID: {r.status_code} {r.text}")
            return 1
        print(f"Registered Bundle ID {bundle_id}.")

    r = requests.get(f"{API}/apps", headers=h, params={"filter[bundleId]": bundle_id})
    r.raise_for_status()
    if not r.json()["data"]:
        print(
            "::error::No app record in App Store Connect for this Bundle ID. Apple does not allow creating "
            "apps through the API: open https://appstoreconnect.apple.com/apps -> '+' -> New App, pick Bundle ID "
            f"'{bundle_id}' (now registered), save, then re-run this workflow."
        )
        return 1
    print(f"App record found: {r.json()['data'][0]['attributes']['name']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
