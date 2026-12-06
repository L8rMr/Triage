#!/usr/bin/env python3
"""Turn the Developer ID private key (a GitHub secret) into a .p12 for CI.

The certificate itself is public, so it isn't kept anywhere: this asks the App Store Connect API for the team's
Developer ID Application certificates and keeps the one whose public key matches the private key.

  devid_cert.py <private-key.pem> <asc-key.p8> <asc-key-id> <asc-issuer-id> <out.p12> <p12-password>
"""
import json, sys, time, urllib.request
import jwt  # PyJWT
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.serialization import pkcs12

key_pem, p8, kid, iss, out, pw = sys.argv[1:7]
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
req = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
data = json.load(urllib.request.urlopen(req))["data"]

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
        sys.exit(0)

sys.exit(f"No Developer ID Application certificate matches the private key ({len(data)} found)")
