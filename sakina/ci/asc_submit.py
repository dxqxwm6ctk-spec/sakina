"""Puts an uploaded build on the App Store version and submits it for App Review.

Steps: wait until Apple finishes processing the build -> find or create the App Store version
(BUILD_NAME) -> attach the build -> set the release type and "What's New" -> submit for review.

Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID (default app.alhasan.sakina),
     BUILD_NAME, BUILD_NUMBER, RELEASE ("manual" | "after_approval"), WHATS_NEW (optional),
     SUBMIT ("true" | "false": false stops after attaching the build).

Store texts (Arabic page): store/ios/description.txt, and store/ios/whats_new.txt when WHATS_NEW is empty.
"""
import os
import sys
import time
from pathlib import Path

import jwt
import requests

API = "https://api.appstoreconnect.apple.com/v1"
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}


STORE = Path(__file__).resolve().parent.parent / "store" / "ios"


def store_text(name: str) -> str:
    f = STORE / f"{name}.txt"
    return f.read_text(encoding="utf-8").strip() if f.exists() else ""


def headers() -> dict:
    now = int(time.time())  # tokens live 20 minutes, so a fresh one is made for every call
    tok = jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"},
        os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"},
    )
    return {"Authorization": f"Bearer {tok}", "Content-Type": "application/json"}


def call(method: str, path: str, ok_missing: bool = False, **kw):
    r = requests.request(method, f"{API}{path}", headers=headers(), timeout=60, **kw)
    if r.status_code >= 300:
        if ok_missing and r.status_code in (404, 409):
            return None
        errors = r.json().get("errors", []) if r.headers.get("content-type", "").startswith("application/json") else []
        detail = "\n".join(f"  - {e.get('title')}: {e.get('detail')}" for e in errors) or r.text[:800]
        raise SystemExit(f"::error::{method} {path} -> {r.status_code}\n{detail}")
    return r.json() if r.content else {}


def main() -> int:
    bundle_id = os.environ.get("BUNDLE_ID") or "app.alhasan.sakina"
    version, number = os.environ["BUILD_NAME"], os.environ["BUILD_NUMBER"]
    release = "MANUAL" if os.environ.get("RELEASE", "manual") == "manual" else "AFTER_APPROVAL"
    whats_new = (os.environ.get("WHATS_NEW") or "").strip()
    submit = os.environ.get("SUBMIT", "true") == "true"

    apps = call("GET", "/apps", params={"filter[bundleId]": bundle_id})["data"]
    if not apps:
        print(f"::error::No App Store Connect app for {bundle_id}")
        return 1
    app_id = apps[0]["id"]

    # 1. Wait for processing (usually 10-30 minutes after the upload).
    print(f"Waiting for build {version} ({number}) to finish processing…")
    build = None
    deadline = time.time() + 90 * 60
    while time.time() < deadline:
        data = call("GET", "/builds", params={
            "filter[app]": app_id, "filter[version]": number,
            "filter[preReleaseVersion.version]": version, "limit": 1})["data"]
        state = data[0]["attributes"]["processingState"] if data else "NOT_FOUND_YET"
        if state == "VALID":
            build = data[0]
            break
        if state in ("FAILED", "INVALID"):
            print(f"::error::Apple rejected the build while processing it ({state}). Check the email from App Store Connect.")
            return 1
        print(f"  {state} — checking again in 60 s")
        time.sleep(60)
    if build is None:
        print("::error::The build did not finish processing within 90 minutes. Re-run this job later.")
        return 1
    if build["attributes"].get("usesNonExemptEncryption") is None:
        call("PATCH", f"/builds/{build['id']}", json={"data": {
            "type": "builds", "id": build["id"], "attributes": {"usesNonExemptEncryption": False}}})
    print("Build processed.")

    # Swapping the build of a version already sent: withdraw that submission first,
    # then wait until the version can be edited again (Apple takes a moment).
    if os.environ.get("CANCEL_REVIEW") == "true":
        active = call("GET", "/reviewSubmissions", params={
            "filter[app]": app_id, "filter[platform]": "IOS",
            "filter[state]": "WAITING_FOR_REVIEW,IN_REVIEW,UNRESOLVED_ISSUES"})["data"]
        for sub in active:
            call("PATCH", f"/reviewSubmissions/{sub['id']}", json={"data": {
                "type": "reviewSubmissions", "id": sub["id"], "attributes": {"canceled": True}}})
            print(f"Withdrew the earlier submission ({sub['attributes'].get('state')}) from review.")
        for _ in range(45):
            busy = call("GET", "/reviewSubmissions", params={
                "filter[app]": app_id, "filter[platform]": "IOS",
                "filter[state]": "WAITING_FOR_REVIEW,IN_REVIEW,CANCELING"})["data"]
            vs = call("GET", f"/apps/{app_id}/appStoreVersions", params={"filter[platform]": "IOS", "limit": 50})["data"]
            st = next((v["attributes"]["appStoreState"] for v in vs if v["attributes"]["versionString"] == version), None)
            if not busy and (st is None or st in EDITABLE):
                break
            print(f"  version {version}: {st}; submissions still open: {len(busy)} — checking again in 20 s")
            time.sleep(20)
        else:
            print("::error::The earlier submission is still being withdrawn. Run this again in a few minutes.")
            return 1

    # An approved version waiting for a manual release blocks a new version: publish it first.
    if os.environ.get("RELEASE_PENDING") == "true":
        vs = call("GET", f"/apps/{app_id}/appStoreVersions", params={"filter[platform]": "IOS", "limit": 50})["data"]
        for v in vs:
            if v["attributes"]["appStoreState"] == "PENDING_DEVELOPER_RELEASE":
                call("POST", "/appStoreVersionReleaseRequests", json={"data": {
                    "type": "appStoreVersionReleaseRequests",
                    "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": v["id"]}}}}})
                print(f"Released {v['attributes']['versionString']} to the App Store.")
                for _ in range(45):
                    cur = call("GET", f"/appStoreVersions/{v['id']}")["data"]["attributes"]["appStoreState"]
                    if cur != "PENDING_DEVELOPER_RELEASE":
                        print(f"  {v['attributes']['versionString']} is now {cur}.")
                        break
                    time.sleep(20)

    # 2. The App Store version: reuse the one being prepared, or create it.
    versions = call("GET", f"/apps/{app_id}/appStoreVersions", params={"filter[platform]": "IOS", "limit": 50})["data"]
    same = [v for v in versions if v["attributes"]["versionString"] == version]
    editable = [v for v in versions if v["attributes"]["appStoreState"] in EDITABLE]
    if same and same[0]["attributes"]["appStoreState"] not in EDITABLE:
        print(f"::error::Version {version} is already {same[0]['attributes']['appStoreState']}. "
              "Raise the version (pubspec.yaml or the workflow's version field) and run again.")
        return 1
    attrs = {"releaseType": release}
    if same:
        ver_id = same[0]["id"]
    elif editable:  # only one version can be in preparation: rename it
        ver_id = editable[0]["id"]
        attrs["versionString"] = version
    else:
        ver_id = call("POST", "/appStoreVersions", json={"data": {
            "type": "appStoreVersions",
            "attributes": {"platform": "IOS", "versionString": version, "releaseType": release},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]["id"]
    call("PATCH", f"/appStoreVersions/{ver_id}", json={"data": {"type": "appStoreVersions", "id": ver_id, "attributes": attrs}})
    print(f"App Store version {version} ready ({'manual release' if release == 'MANUAL' else 'released after approval'}).")

    # 3. Attach the build.
    call("PATCH", f"/appStoreVersions/{ver_id}/relationships/build", json={"data": {"type": "builds", "id": build["id"]}})
    print("Build attached to the version.")

    # 4. The store texts. "What's New" is not allowed on an app's very first version, so failures
    # there are only a warning. The files are Arabic, so other languages keep what they have.
    description, news = store_text("description"), store_text("whats_new")
    for loc in call("GET", f"/appStoreVersions/{ver_id}/appStoreVersionLocalizations")["data"]:
        arabic = loc["attributes"]["locale"].startswith("ar")
        if arabic and description:
            call("PATCH", f"/appStoreVersionLocalizations/{loc['id']}", json={"data": {
                "type": "appStoreVersionLocalizations", "id": loc["id"], "attributes": {"description": description}}})
            print("Description updated.")
        text = whats_new or (news if arabic else "")
        if text:
            res = call("PATCH", f"/appStoreVersionLocalizations/{loc['id']}", ok_missing=True, json={"data": {
                "type": "appStoreVersionLocalizations", "id": loc["id"], "attributes": {"whatsNew": text}}})
            if res is None:
                print(f"::warning::Could not set What's New for {loc['attributes']['locale']} (first version?)")

    # 5. The app's name and subtitle (they change only with a version being prepared).
    # A name another app already uses is refused by Apple: then the old name stays.
    for info in call("GET", f"/apps/{app_id}/appInfos")["data"]:
        if info["attributes"].get("state") in ("READY_FOR_DISTRIBUTION", "ACCEPTED", "PENDING_RELEASE"):
            continue  # the live listing, not the one being prepared
        for loc in call("GET", f"/appInfos/{info['id']}/appInfoLocalizations")["data"]:
            arabic = loc["attributes"]["locale"].startswith("ar")
            name = store_text("name" if arabic else "name_en")
            subtitle = store_text("subtitle" if arabic else "subtitle_en")
            want = {k: v for k, v in (("name", name), ("subtitle", subtitle)) if v and loc["attributes"].get(k) != v}
            if not want:
                continue
            res = call("PATCH", f"/appInfoLocalizations/{loc['id']}", ok_missing=True, json={"data": {
                "type": "appInfoLocalizations", "id": loc["id"], "attributes": want}})
            if res is None:
                print(f"::warning::Apple refused the name/subtitle for {loc['attributes']['locale']} "
                      f"({want}); the name may be taken. The old one stays.")
            else:
                print(f"Store name for {loc['attributes']['locale']}: {want}")
        break

    if not submit:
        print("Stopped before submitting (submit = false). Submit from App Store Connect when ready.")
        return 0

    # 6. Submit for review (reusing a draft submission if one is open).
    open_subs = call("GET", "/reviewSubmissions", params={
        "filter[app]": app_id, "filter[platform]": "IOS", "filter[state]": "READY_FOR_REVIEW"})["data"]
    if open_subs:
        sub_id = open_subs[0]["id"]
    else:
        sub_id = call("POST", "/reviewSubmissions", json={"data": {
            "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]["id"]
    items = call("GET", f"/reviewSubmissions/{sub_id}/items")["data"]
    if not items:
        call("POST", "/reviewSubmissionItems", json={"data": {
            "type": "reviewSubmissionItems",
            "relationships": {
                "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
                "appStoreVersion": {"data": {"type": "appStoreVersions", "id": ver_id}}}}})
    call("PATCH", f"/reviewSubmissions/{sub_id}", json={"data": {
        "type": "reviewSubmissions", "id": sub_id, "attributes": {"submitted": True}}})
    print(f"Submitted سَكِينة {version} ({number}) for App Review.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
