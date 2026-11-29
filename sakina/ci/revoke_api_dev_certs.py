#!/usr/bin/env python3
"""Revokes the throwaway development certificates that CI builds leave behind.

Each build runs on a fresh machine, so Xcode's automatic signing creates a new
"Apple Development" certificate through the App Store Connect API key; they pile
up until the account's limit blocks signing. Only development certificates whose
name says "Created via API" are revoked: distribution certificates and those made
from a developer's own Mac are left alone.

Usage: revoke_api_dev_certs.py <AuthKey.p8> <key id> <issuer id>
Standard library only; the ES256 JWT is signed with the openssl command.
"""
import base64
import json
import subprocess
import sys
import time
import urllib.request

API = "https://api.appstoreconnect.apple.com/v1"


def b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def der_to_raw(sig: bytes) -> bytes:
    """ECDSA signature from DER (openssl) to the raw r||s form JWT uses."""
    assert sig[0] == 0x30
    i = 2 if sig[1] < 0x80 else 2 + (sig[1] & 0x7F)
    out = b""
    for _ in range(2):
        assert sig[i] == 0x02
        n = sig[i + 1]
        out += sig[i + 2 : i + 2 + n].lstrip(b"\x00").rjust(32, b"\x00")
        i += 2 + n
    return out


def token(key_path: str, key_id: str, issuer: str) -> str:
    head = b64(json.dumps({"alg": "ES256", "kid": key_id, "typ": "JWT"}).encode())
    now = int(time.time())
    body = b64(json.dumps({"iss": issuer, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"}).encode())
    signing_input = f"{head}.{body}".encode()
    der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key_path], input=signing_input, capture_output=True, check=True).stdout
    return f"{head}.{body}.{b64(der_to_raw(der))}"


def call(method: str, url: str, jwt: str):
    req = urllib.request.Request(url, method=method, headers={"Authorization": f"Bearer {jwt}"})
    with urllib.request.urlopen(req, timeout=30) as r:
        raw = r.read()
        return json.loads(raw) if raw else None


def main() -> None:
    key_path, key_id, issuer = sys.argv[1:4]
    jwt = token(key_path, key_id, issuer)
    certs = call("GET", f"{API}/certificates?filter[certificateType]=DEVELOPMENT,IOS_DEVELOPMENT&limit=200", jwt)["data"]
    print(f"{len(certs)} development certificate(s) on the account")
    revoked = 0
    for c in certs:
        a = c["attributes"]
        label = f"{a.get('name')} / {a.get('displayName')} (expires {a.get('expirationDate', '')[:10]})"
        if "created via api" not in f"{a.get('name', '')} {a.get('displayName', '')}".lower():
            print(f"  kept:    {label}")
            continue
        call("DELETE", f"{API}/certificates/{c['id']}", jwt)
        revoked += 1
        print(f"  revoked: {label}")
    print(f"Revoked {revoked} throwaway certificate(s)")


if __name__ == "__main__":
    main()
