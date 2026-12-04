# Releasing the desktop apps

The macOS and Windows apps never open a release asset straight from the
GitHub API. When the user clicks **Download and verify**, the app:

1. downloads `SHA256SUMS` and `SHA256SUMS.sig` from the release,
2. checks the signature against the release key pinned in the app,
3. downloads the installer and checks its SHA-256 against the signed list,
4. only then saves it to the user's Downloads folder and opens it (macOS) or
   shows it in Explorer (Windows).

If any step fails, nothing is saved or opened. A release without
`SHA256SUMS`, `SHA256SUMS.sig` or an installer for the user's machine is
blocked the same way: the app downloads nothing and offers no link to it.

So every release needs the files below, made with the release key.

## Signature format

`SHA256SUMS.sig` is an ECDSA P-256 signature over the exact bytes of
`SHA256SUMS`, SHA-256 digest, DER encoded. That is what
`openssl dgst -sha256 -sign` writes.

ECDSA P-256 was chosen because both apps verify it with the platform's own
crypto (CryptoKit on macOS, `System.Security.Cryptography.ECDsa` on Windows),
so the update path adds no third party dependency. Ed25519 tools such as
minisign would need a library on Windows.

## One time: create the release key

Do this once, on a maintainer machine, not in CI.

```bash
openssl ecparam -name prime256v1 -genkey -noout -out opsek-release-signing.pem
chmod 600 opsek-release-signing.pem
openssl ec -in opsek-release-signing.pem -pubout -out opsek-release-signing.pub.pem
openssl ec -in opsek-release-signing.pem -pubout -outform DER | base64
```

- Keep `opsek-release-signing.pem` offline and backed up (encrypted). Never
  commit it.
- Paste the base64 line printed by the last command into **both**:
  - `macos/GUI/Packages/Data/Sources/Data/Updates/ReleaseSigningKey.swift`
    (`publicKeyBase64`)
  - `windows/GUI/src/OpsekHardening.Data/Updates/ReleaseSigningKey.cs`
    (`PublicKeyBase64`)
- Run both test suites: `PinnedKey_IsEmptyOrAP256Key` (Windows) and
  `testPinnedKeyIsEmptyOrAP256Key` (macOS) fail if the pasted value is not a
  P-256 public key.
- Publish `opsek-release-signing.pub.pem` (for example in the repository and
  on opsek.io) so users can check releases by hand.

Until a key is pinned, both apps refuse every download. That is the intended
state while no release exists; the key must be pinned before the first
release is built, since an app only trusts the key it ships with.

## Asset names

The apps pick assets by name:

| Asset | Name | Picked by |
|---|---|---|
| macOS installer | `OpsekHardening-<version>.dmg` | macOS app: first asset ending in `.dmg` |
| Windows installer | `OpsekHardening-<version>-win-x64.zip` and `OpsekHardening-<version>-win-arm64.zip` | Windows app: name contains `win-x64` or `win-arm64` (machine architecture) and ends in `.zip`, `.msix`, `.msi` or `.exe` |
| Checksums | `SHA256SUMS` | exact name |
| Signature | `SHA256SUMS.sig` | exact name |

`SHA256SUMS` must list each installer under exactly the name it has in the
release, once.

## Every release

From the folder that holds the built installers:

```bash
VERSION=1.1.0
shasum -a 256 \
  "OpsekHardening-$VERSION.dmg" \
  "OpsekHardening-$VERSION-win-x64.zip" \
  "OpsekHardening-$VERSION-win-arm64.zip" > SHA256SUMS

openssl dgst -sha256 -sign opsek-release-signing.pem -out SHA256SUMS.sig SHA256SUMS

# Check before publishing: must print "Verified OK"
openssl dgst -sha256 -verify opsek-release-signing.pub.pem -signature SHA256SUMS.sig SHA256SUMS
shasum -a 256 -c SHA256SUMS
```

Then tag and publish. The tag is signed with the maintainer's personal key
(see `SECURITY.md` for commit and tag signing):

```bash
git tag -s "v$VERSION" -m "v$VERSION"
git push origin "v$VERSION"
gh release create "v$VERSION" --verify-tag \
  "OpsekHardening-$VERSION.dmg" \
  "OpsekHardening-$VERSION-win-x64.zip" \
  "OpsekHardening-$VERSION-win-arm64.zip" \
  SHA256SUMS SHA256SUMS.sig
```

The macOS DMG is still signed and notarized by `macos/GUI/Tools/package-dmg.sh`;
the checksums do not replace notarization, they bind the file to the release
key.

## Checking a release by hand

```bash
openssl dgst -sha256 -verify opsek-release-signing.pub.pem -signature SHA256SUMS.sig SHA256SUMS
shasum -a 256 -c SHA256SUMS --ignore-missing
```

## Rotating the key

Apps only trust the key they ship with. To rotate, release a version of both
apps that pins the new key, signed with the old key, and sign later releases
with the new key. A release signed with a key the app does not know is
reported as "not signed with the Opsek release key" and blocked.
