#!/usr/bin/env python3
"""Sparkle's EdDSA signature for an update, without Sparkle's sign_update tool.

  sparkle_sign.py <file> <expected-public-key-base64>     (private key in $SPARKLE_ED_PRIVATE_KEY)

Prints what goes into the appcast's <enclosure>: sparkle:edSignature="…" length="…". Accepts the key as Sparkle's
32-byte seed or the older 64-byte form, and ignores stray characters a pasted secret picks up. Refuses a key whose
public half isn't the one built into the app, since copies in the field would reject every update it signs.
"""
import base64, os, re, sys
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives import serialization

path, expected = sys.argv[1], sys.argv[2].strip()
raw = re.sub(r"[^A-Za-z0-9+/]", "", os.environ.get("SPARKLE_ED_PRIVATE_KEY", ""))
raw += "=" * (-len(raw) % 4)
try:
    b = base64.b64decode(raw)
except Exception as e:
    sys.exit(f"SPARKLE_ED_PRIVATE_KEY isn't base64: {e}")
if len(b) not in (32, 64, 96):
    sys.exit(f"SPARKLE_ED_PRIVATE_KEY decodes to {len(b)} bytes, expected 32 (or 64)")
key = Ed25519PrivateKey.from_private_bytes(b[:32])
pub = base64.b64encode(key.public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw)).decode()
if expected and pub != expected:
    sys.exit(f"SPARKLE_ED_PRIVATE_KEY's public key {pub} isn't the app's SUPublicEDKey {expected}")
data = open(path, "rb").read()
print(f'sparkle:edSignature="{base64.b64encode(key.sign(data)).decode()}" length="{len(data)}"')
