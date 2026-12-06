#!/usr/bin/env python3
"""Turn the Developer ID private key (a GitHub secret) into a .p12 for CI.

The certificate itself is public, so it isn't kept anywhere: this asks the App Store Connect API for the team's
Developer ID Application certificates and keeps the one whose public key matches the private key.

  devid_cert.py <private-key.pem> <asc-key.p8> <asc-key-id> <asc-issuer-id> <out.p12> <p12-password> [<bundle-id> <out.provisionprofile>]

With a bundle ID it also writes a Developer ID provisioning profile for that app and this certificate (making one
through the API the first time), since the export can't make it: the API key has no cloud-signing access.
"""
import json, sys, time, urllib.request
import jwt  # PyJWT
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.serialization import pkcs12

key_pem, p8, kid, iss, out, pw = sys.argv[1:7]
bundle, prof_out = (sys.argv[7], sys.argv[8]) if len(sys.argv) > 8 else (None, None)
import base64, re
# A pasted secret can lose its line breaks, have its dashes turned into em dashes by a phone keyboard, or pick up
# stray text: drop the BEGIN/END labels, keep the base64 that starts the key (DER always opens with "MII"), decode it.
raw = open(key_pem, encoding="utf-8", errors="ignore").read()
raw = re.sub(r"(BEGIN|END)\s+(RSA\s+)?PRIVATE\s+KEY", " ", raw)
b64 = re.sub(r"[^A-Za-z0-9+/=]", "", raw)
at = b64.find("MII")
if at < 0:
    sys.exit(f"DEVID_PRIVATE_KEY doesn't look like a private key ({len(b64)} base64 characters, no key start found)")
b64 = b64[at:].split("=")[0]
b64 += "=" * (-len(b64) % 4)
try:
    key = serialization.load_der_private_key(base64.b64decode(b64), None)
except Exception as e:
    sys.exit(f"DEVID_PRIVATE_KEY couldn't be read ({len(b64)} base64 characters): {e}")
mine = key.public_key().public_numbers()

now = int(time.time())
token = jwt.encode({"iss": iss, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"},
                   open(p8).read(), algorithm="ES256", headers={"kid": kid, "typ": "JWT"})
url = ("https://api.appstoreconnect.apple.com/v1/certificates"
       "?filter[certificateType]=DEVELOPER_ID_APPLICATION_G2,DEVELOPER_ID_APPLICATION&limit=200")
API = "https://api.appstoreconnect.apple.com/v1/"

def call(path, body=None):
    r = urllib.request.Request(path if path.startswith("http") else API + path,
                               data=json.dumps(body).encode() if body else None,
                               method="POST" if body else "GET",
                               headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"})
    try:
        return json.load(urllib.request.urlopen(r))
    except urllib.error.HTTPError as e:
        sys.exit(f"App Store Connect API {e.code} on {path}: {e.read().decode()[:600]}")

import urllib.error
data = call(url)["data"]

import base64
for c in data:
    cert = x509.load_der_x509_certificate(base64.b64decode(c["attributes"]["certificateContent"]))
    if cert.public_key().public_numbers() == mine:
        enc = (serialization.PrivateFormat.PKCS12.encryption_builder()
               .kdf_rounds(50000)
               .key_cert_algorithm(pkcs12.PBES.PBESv1SHA1And3KeyTripleDESCBC)
               .hmac_hash(hashes.SHA1())
               .build(pw.encode()))
        open(out, "wb").write(pkcs12.serialize_key_and_certificates(b"Developer ID", key, cert, None, enc))
        print(f"Developer ID certificate {c['id']}, valid until {cert.not_valid_after_utc:%Y-%m-%d}")
        if bundle:
            from urllib.parse import quote
            bids = call(f"bundleIds?filter[identifier]={quote(bundle)}&limit=50")["data"]
            bids = [b for b in bids if b["attributes"]["identifier"] == bundle]
            if not bids:
                sys.exit(f"No App ID {bundle} in the developer account")
            bid = next((b for b in bids if b["attributes"].get("platform") in ("MAC_OS", "UNIVERSAL")), bids[0])["id"]
            name = f"Triage Developer ID {c['id']}"
            found = call(f"profiles?filter[name]={quote(name)}&filter[profileType]=MAC_APP_DIRECT&filter[profileState]=ACTIVE")["data"]
            prof = found[0] if found else call("profiles", {"data": {"type": "profiles",
                "attributes": {"name": name, "profileType": "MAC_APP_DIRECT"},
                "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bid}},
                                  "certificates": {"data": [{"type": "certificates", "id": c["id"]}]}}}})["data"]
            open(prof_out, "wb").write(base64.b64decode(prof["attributes"]["profileContent"]))
            print(f"Developer ID profile '{name}' ({'existing' if found else 'new'})")
        sys.exit(0)

sys.exit(f"No Developer ID Application certificate matches the private key ({len(data)} found)")
