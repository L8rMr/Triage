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
import re, textwrap
# A pasted secret can lose its line breaks or pick up stray text around it: keep only the base64 between the
# BEGIN/END lines and lay it out again.
raw = open(key_pem).read()
m = re.search(r"-----BEGIN ([A-Z ]*PRIVATE KEY)-----(.*?)-----END \1-----", raw, re.S)
if not m:
    sys.exit("DEVID_PRIVATE_KEY has no -----BEGIN … PRIVATE KEY----- / -----END … PRIVATE KEY----- block")
body = "\n".join(textwrap.wrap(re.sub(r"[^A-Za-z0-9+/=]", "", m.group(2)), 64))
key = serialization.load_pem_private_key(f"-----BEGIN {m.group(1)}-----\n{body}\n-----END {m.group(1)}-----\n".encode(), None)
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
