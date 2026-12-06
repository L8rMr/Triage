# Makes test/appstore-fixtures.json: a fake "Apple" chain (root P-384 → intermediate P-384 → leaf P-256) with Apple's
# marker extensions, and StoreKit-style JWSs signed by it, plus one signed by a leaf WITHOUT the marker.
# python3 -I test/make-fixtures.py  (needs `cryptography`)
import base64, json, hashlib, datetime, sys, os
from cryptography import x509
from cryptography.x509.oid import NameOID, ObjectIdentifier
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives.asymmetric.utils import decode_dss_signature

def name(n): return x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, n)])
def cert(subject, key, issuer, issuer_key, h, marker=None, ca=False):
    now = datetime.datetime(2025, 1, 1)
    b = (x509.CertificateBuilder().subject_name(name(subject)).issuer_name(name(issuer)).public_key(key.public_key())
         .serial_number(x509.random_serial_number()).not_valid_before(now).not_valid_after(now + datetime.timedelta(days=3650))
         .add_extension(x509.BasicConstraints(ca=ca, path_length=None), critical=True))
    if marker: b = b.add_extension(x509.UnrecognizedExtension(ObjectIdentifier(marker), b"\x05\x00"), critical=False)
    return b.sign(issuer_key, h)

root_k, mid_k, leaf_k, rogue_k = ec.generate_private_key(ec.SECP384R1()), ec.generate_private_key(ec.SECP384R1()), ec.generate_private_key(ec.SECP256R1()), ec.generate_private_key(ec.SECP256R1())
root = cert("Test Root G3", root_k, "Test Root G3", root_k, hashes.SHA384(), ca=True)
mid = cert("Test WWDR", mid_k, "Test Root G3", root_k, hashes.SHA384(), marker="1.2.840.113635.100.6.2.1", ca=True)
leaf = cert("Test StoreKit", leaf_k, "Test WWDR", mid_k, hashes.SHA256(), marker="1.2.840.113635.100.6.11.1")
rogue = cert("A developer cert", rogue_k, "Test WWDR", mid_k, hashes.SHA256())    # chains fine, no App Store marker

der = lambda c: base64.b64encode(c.public_bytes(serialization.Encoding.DER)).decode()
u = lambda b: base64.urlsafe_b64encode(b).rstrip(b"=").decode()
def jws(payload, k, chain):
    h = u(json.dumps({"alg": "ES256", "x5c": [der(c) for c in chain]}).encode()); p = u(json.dumps(payload).encode())
    r, s = decode_dss_signature(k.sign(f"{h}.{p}".encode(), ec.ECDSA(hashes.SHA256())))
    return f"{h}.{p}.{u(r.to_bytes(32, 'big') + s.to_bytes(32, 'big'))}"

tx = lambda env, n: {"transactionId": f"2000{n}", "originalTransactionId": f"1999{n}", "bundleId": "com.alenlvovich.triage.ios",
                     "productId": "com.alenlvovich.triage.pro", "purchaseDate": 1764547200000, "originalPurchaseDate": 1764547200000, "environment": env}
out = {
    "root": hashlib.sha256(root.public_bytes(serialization.Encoding.DER)).hexdigest(),
    "production": jws(tx("Production", 1), leaf_k, [leaf, mid, root]),
    "sandbox": jws(tx("Sandbox", 2), leaf_k, [leaf, mid, root]),
    "rogue": jws(tx("Production", 3), rogue_k, [rogue, mid, root]),
}
open(os.path.join(os.path.dirname(__file__), "appstore-fixtures.json"), "w").write(json.dumps(out, indent=1))
print("ok")
