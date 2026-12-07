#!/usr/bin/env python3
"""Sign a release's SHA256SUMS with the release key on a YubiKey.

The key is the ECCP256 key in PIV slot 9c. The signature is ECDSA P-256 over
SHA-256, DER encoded. The script verifies it against the public key in the
slot's certificate, or against the key given with --public-key, and then
writes it next to the input as SHA256SUMS.sig. That key must be one of the
keys pinned in the apps.

Run it with the Python that ships with Homebrew's ykman, which has yubikit:

    "$(brew --prefix ykman)/libexec/bin/python3" tools/release/sign-sha256sums.py SHA256SUMS

See docs/RELEASING.md.
"""

import argparse
import base64
import getpass
import re
import sys
from pathlib import Path

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec
from ykman.device import list_all_devices
from yubikit.core import InvalidPinError
from yubikit.core.smartcard import SmartCardConnection
from yubikit.piv import KEY_TYPE, SLOT, PivSession

PINNED_FILE = (
    Path(__file__).resolve().parents[2]
    / "macos/GUI/Packages/Data/Sources/Data/Updates/ReleaseSigningKey.swift"
)


def fail(message):
    sys.exit(f"error: {message}")


def pinned_keys(path):
    """Return the quoted entries of the publicKeysBase64 list, minus // comment lines."""
    match = re.search(r"publicKeysBase64:\s*\[String\]\s*=\s*\[(.*?)\]", path.read_text(), re.S)
    if not match:
        fail(f"no publicKeysBase64 list in {path}")
    lines = [line for line in match.group(1).splitlines() if not line.strip().startswith("//")]
    return re.findall(r'"([^"]*)"', "\n".join(lines))


def spki_base64(public_key):
    der = public_key.public_bytes(
        serialization.Encoding.DER, serialization.PublicFormat.SubjectPublicKeyInfo
    )
    return base64.b64encode(der).decode()


def open_yubikey(serial):
    devices = list_all_devices([SmartCardConnection])
    if serial is not None:
        devices = [(device, info) for device, info in devices if info.serial == serial]
    if len(devices) != 1:
        found = ", ".join(str(info.serial) for _, info in devices) or "none"
        fail(f"connect exactly one YubiKey, or pass --serial (found: {found})")
    return devices[0]


def main():
    parser = argparse.ArgumentParser(
        description="Sign SHA256SUMS with the ECCP256 key in PIV slot 9c of a YubiKey "
        "and write SHA256SUMS.sig (DER)."
    )
    parser.add_argument("sums", nargs="?", default="SHA256SUMS", type=Path,
                        help="file to sign (default: SHA256SUMS)")
    parser.add_argument("--public-key", type=Path, metavar="PEM",
                        help="verify against this public key instead of the slot 9c certificate")
    parser.add_argument("--serial", type=int, help="YubiKey serial, when several are connected")
    parser.add_argument("--pinned", type=Path, default=PINNED_FILE, metavar="FILE",
                        help="ReleaseSigningKey.swift holding the pinned keys (default: this repository's)")
    args = parser.parse_args()

    data = args.sums.read_bytes()
    pinned = pinned_keys(args.pinned)
    device, info = open_yubikey(args.serial)

    with device.open_connection(SmartCardConnection) as connection:
        piv = PivSession(connection)
        if args.public_key:
            public_key = serialization.load_pem_public_key(args.public_key.read_bytes())
        else:
            try:
                public_key = piv.get_certificate(SLOT.SIGNATURE).public_key()
            except Exception as error:
                fail(f"no certificate in slot 9c ({error}); create one or pass --public-key")
        if not (isinstance(public_key, ec.EllipticCurvePublicKey)
                and isinstance(public_key.curve, ec.SECP256R1)):
            fail("the slot 9c key is not ECCP256")

        key = spki_base64(public_key)
        if key not in pinned:
            fail(f"key {key} is not pinned in {args.pinned}; the apps would reject this signature")

        try:
            piv.verify_pin(getpass.getpass(f"PIV PIN for YubiKey {info.serial}: "))
        except InvalidPinError as error:
            fail(f"wrong PIN, {error.attempts_remaining} attempts left")
        print("Touch the YubiKey.", file=sys.stderr)
        signature = piv.sign(SLOT.SIGNATURE, KEY_TYPE.ECCP256, data, hashes.SHA256())

    try:
        public_key.verify(signature, data, ec.ECDSA(hashes.SHA256()))
    except InvalidSignature:
        fail("the signature does not verify against the public key; nothing written")

    output = args.sums.with_name(args.sums.name + ".sig")
    output.write_bytes(signature)
    print(f"Wrote {output}")
    print(f"Signed by YubiKey {info.serial}, slot 9c, pinned key {pinned.index(key) + 1} of {len(pinned)}:")
    print(key)


if __name__ == "__main__":
    main()
