"""App Store screenshots of one version: download them, or replace them with edited copies.

MODE=download: saves every screenshot of VERSION to screens/<locale>/<displayType>/<NN>.png
MODE=upload:   withdraws VERSION from review if needed, then for each folder under screens/
               replaces that set's screenshots with the files there (in name order).
               Submit again afterwards with appstore-submit.yml.
Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID, VERSION, MODE.
"""
import hashlib
import os
import time
from pathlib import Path

import requests

from asc_submit import EDITABLE, call

OUT = Path("screens")


def main() -> int:
    bundle_id = os.environ.get("BUNDLE_ID") or "app.alhasan.sakina"
    version, mode = os.environ["VERSION"], os.environ.get("MODE", "download")
    app_id = call("GET", "/apps", params={"filter[bundleId]": bundle_id})["data"][0]["id"]
    vs = call("GET", f"/apps/{app_id}/appStoreVersions", params={"filter[platform]": "IOS", "limit": 50})["data"]
    ver = next(v for v in vs if v["attributes"]["versionString"] == version)
    print(f"{version}: {ver['attributes']['appStoreState']}")

    if mode == "upload" and ver["attributes"]["appStoreState"] not in EDITABLE:
        for sub in call("GET", "/reviewSubmissions", params={
                "filter[app]": app_id, "filter[platform]": "IOS",
                "filter[state]": "WAITING_FOR_REVIEW,IN_REVIEW,UNRESOLVED_ISSUES"})["data"]:
            call("PATCH", f"/reviewSubmissions/{sub['id']}", json={"data": {
                "type": "reviewSubmissions", "id": sub["id"], "attributes": {"canceled": True}}})
            print("Withdrew the submission from review.")
        for _ in range(60):
            st = call("GET", f"/appStoreVersions/{ver['id']}")["data"]["attributes"]["appStoreState"]
            if st in EDITABLE:
                break
            print(f"  {st} — waiting 20 s")
            time.sleep(20)
        else:
            raise SystemExit("::error::The version did not become editable.")

    for loc in call("GET", f"/appStoreVersions/{ver['id']}/appStoreVersionLocalizations")["data"]:
        locale = loc["attributes"]["locale"]
        for s in call("GET", f"/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")["data"]:
            kind = s["attributes"]["screenshotDisplayType"]
            folder = OUT / locale / kind
            shots = call("GET", f"/appScreenshotSets/{s['id']}/appScreenshots")["data"]
            if mode == "download":
                folder.mkdir(parents=True, exist_ok=True)
                for i, sh in enumerate(shots, 1):
                    a = sh["attributes"]["imageAsset"]
                    url = a["templateUrl"].replace("{w}", str(a["width"])).replace("{h}", str(a["height"])).replace("{f}", "png")
                    (folder / f"{i:02d}.png").write_bytes(requests.get(url, timeout=120).content)
                print(f"{locale} {kind}: {len(shots)} downloaded")
                continue
            files = sorted(folder.glob("*.png")) if folder.is_dir() else []
            if not files:
                print(f"{locale} {kind}: no new files, left as is")
                continue
            for sh in shots:
                call("DELETE", f"/appScreenshots/{sh['id']}")
            for f in files:
                data = f.read_bytes()
                res = call("POST", "/appScreenshots", json={"data": {
                    "type": "appScreenshots",
                    "attributes": {"fileName": f.name, "fileSize": len(data)},
                    "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": s["id"]}}}}})["data"]
                for op in res["attributes"]["uploadOperations"]:
                    part = data[op["offset"]:op["offset"] + op["length"]]
                    requests.request(op["method"], op["url"], data=part, timeout=300,
                                     headers={h["name"]: h["value"] for h in op["requestHeaders"]}).raise_for_status()
                call("PATCH", f"/appScreenshots/{res['id']}", json={"data": {
                    "type": "appScreenshots", "id": res["id"],
                    "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
            print(f"{locale} {kind}: replaced with {len(files)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
