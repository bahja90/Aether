#!/usr/bin/env python3
"""Sign an Aether update manifest with Ed25519.

The private key never belongs in this repository. Keep it in the signing Mac's
Keychain or another approved secret store and pass it via AETHER_UPDATE_SIGNING_KEY
(base64 of the 32-byte raw private key).

  python3 Packaging/sign-update-manifest.py --generate        # prints a new key pair
  AETHER_UPDATE_SIGNING_KEY=... python3 Packaging/sign-update-manifest.py manifest.json

Put the printed public key in the app's Info.plist as AetherUpdatePublicKey.
Requires: pip install cryptography
"""
import base64, json, os, sys
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives import serialization

RAW = dict(encoding=serialization.Encoding.Raw, format=serialization.PublicFormat.Raw)

def payload(m):
    return "\n".join([m["version"], str(m["build"]), m["minimumSystemVersion"], m["downloadURL"], m["sha256"].lower()]).encode()

if sys.argv[1:] == ["--generate"]:
    key = Ed25519PrivateKey.generate()
    private = key.private_bytes(serialization.Encoding.Raw, serialization.PrivateFormat.Raw, serialization.NoEncryption())
    print("AETHER_UPDATE_SIGNING_KEY (keep secret):", base64.b64encode(private).decode())
    print("AetherUpdatePublicKey (Info.plist):     ", base64.b64encode(key.public_key().public_bytes(**RAW)).decode())
    sys.exit(0)

if len(sys.argv) != 2 or "AETHER_UPDATE_SIGNING_KEY" not in os.environ:
    sys.exit(__doc__)
path = sys.argv[1]
manifest = json.load(open(path))
key = Ed25519PrivateKey.from_private_bytes(base64.b64decode(os.environ["AETHER_UPDATE_SIGNING_KEY"]))
manifest["signature"] = base64.b64encode(key.sign(payload(manifest))).decode()
json.dump(manifest, open(path, "w"), indent=2)
print("Signed", path)
