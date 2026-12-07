# Releasing Opsek Hardening

## How the apps verify a release

The macOS and Windows apps check the latest release of
`Opsek/opsek-hardening` on GitHub. When the user clicks
**Download and verify**, the app:

1. takes the version from the release tag (`v1.2.3` gives `1.2.3`) and
   offers the download only when that version is newer than the running app;
2. picks the one installer name that version allows (table below);
3. downloads `SHA256SUMS` and `SHA256SUMS.sig` and checks that the signature
   verifies under one of the release keys pinned in the app;
4. checks that `SHA256SUMS` lists that exact installer name, once;
5. downloads the installer and checks its SHA-256 against that line;
6. saves it to the user's Downloads folder, then opens it (macOS) or shows
   it in Explorer (Windows).

If any step fails, nothing is saved or opened, and the app offers no link to
the file.

| Asset | Name |
|---|---|
| macOS installer | `OpsekHardening-<version>.dmg` |
| Windows installer | `OpsekHardening-<version>-win-x64.msi`, `OpsekHardening-<version>-win-arm64.msi` |
| Checksums | `SHA256SUMS`, one `shasum -a 256` line per installer |
| Signature | `SHA256SUMS.sig`: ECDSA P-256 over SHA-256 of the exact `SHA256SUMS` bytes, DER encoded |

Because the installer name carries the version, a signed installer from one
release cannot be published again under a newer tag.

## Release keys

There are two release keys. Each is generated on its own YubiKey 5 (PIV
slot 9c, ECCP256), and its private key never leaves that YubiKey. The apps
accept a signature from either key, so losing one YubiKey does not stop
releases.

The public keys are pinned, as base64 SubjectPublicKeyInfo DER, in:

| App | File | List |
|---|---|---|
| macOS | `macos/GUI/Packages/Data/Sources/Data/Updates/ReleaseSigningKey.swift` | `publicKeysBase64` |
| Windows | `windows/GUI/src/OpsekHardening.Data/Updates/ReleaseSigningKey.cs` | `PublicKeysBase64` |

Both lists must be identical, in the same order; the tests of each app
compare them. While a list is empty, or holds an entry that is not a P-256
public key, the app refuses every download. `package-dmg.sh` refuses to
build a DMG, and a Release build of `OpsekHardening.App` fails, while the
list is empty. Debug builds and tests work with an empty list.

## Tools

- `ykman` (`brew install ykman`) and `openssl` (the macOS one works). The
  Python that ships with `ykman` includes `yubikit`, which
  `tools/release/sign-sha256sums.py` uses:

  ```bash
  "$(brew --prefix ykman)/libexec/bin/python3"
  ```

- Build machine: macOS with Xcode 16, `xcodegen` and `create-dmg`
  (`brew install xcodegen create-dmg`). A VM is fine.
- Signing Mac: Command Line Tools (`codesign`, `notarytool`, `stapler`),
  `create-dmg`, and the Developer ID Application certificate with its private
  key in the login keychain.

## Key ceremony, once per YubiKey

Do this for YubiKey 1, then for YubiKey 2. Connect one YubiKey at a time.

1. Set the PIN, the PUK and a management key protected by the PIN. The
   factory PIN is `123456` and the factory PUK is `12345678`. Keep the new
   PIN and PUK offline.

   ```bash
   ykman piv access change-pin
   ykman piv access change-puk
   ykman piv access change-management-key --generate --protect
   ```

   If the YubiKey's PIV application was used before, run `ykman piv reset`
   first. It erases every PIV key and certificate on the YubiKey.

2. Generate the key in slot 9c. Every signature then needs the PIN and a
   touch.

   ```bash
   N=1   # 2 for the second YubiKey
   ykman piv keys generate --algorithm ECCP256 \
     --pin-policy ALWAYS --touch-policy ALWAYS 9c release-key-$N.pem
   ```

3. Create a self-signed certificate in slot 9c. The signing script reads the
   public key from it.

   ```bash
   ykman piv certificates generate --subject "CN=Opsek Hardening release key $N" \
     --valid-days 3650 9c release-key-$N.pem
   ```

4. Export the public key, checked against the private key in the slot, and
   note the serial number:

   ```bash
   ykman piv keys export --verify 9c release-key-$N.pem
   ykman piv info
   ykman list --serials
   ```

   `ykman piv info` shows slot 9c with an ECCP256 key.

5. Convert the public key to base64 SubjectPublicKeyInfo DER:

   ```bash
   openssl pkey -pubin -in release-key-$N.pem -outform DER | openssl base64 -A; echo
   ```

   The output is one line of 124 characters starting with
   `MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE`.

After both YubiKeys, add both lines to both files, in the same order:

```swift
static let publicKeysBase64: [String] = [
    "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE...", // YubiKey 1, serial 12345678
    "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE...", // YubiKey 2, serial 23456789
]
```

```csharp
public static readonly IReadOnlyList<string> PublicKeysBase64 =
[
    "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE...", // YubiKey 1, serial 12345678
    "MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE...", // YubiKey 2, serial 23456789
];
```

Then run the tests and commit:

```bash
(cd macos/GUI/Packages/Data && swift test)
(cd windows/GUI && dotnet test tests/OpsekHardening.Data.Tests)
```

They fail if an entry is not a P-256 public key, if a key is listed twice,
or if the two lists differ. Keep `release-key-1.pem` and `release-key-2.pem`;
they are public and are used below to check signatures.

## Releasing v1.0.0 for macOS

### 1. Set the version

```bash
VERSION=1.0.0
sed -i '' "s/MARKETING_VERSION: \"[0-9.]*\"/MARKETING_VERSION: \"$VERSION\"/" macos/GUI/project.yml
sed -i '' "s/MARKETING_VERSION = [0-9.]*;/MARKETING_VERSION = $VERSION;/" \
  macos/GUI/OpsekHardening.xcodeproj/project.pbxproj
sed -i '' -e "s/^# Version: .*/# Version: $VERSION/" \
  -e "s/^readonly SCRIPT_VERSION=\"[0-9.]*\"/readonly SCRIPT_VERSION=\"$VERSION\"/" macos/main.sh
sed -i '' "s/SCRIPT_VERSION:-[0-9.]*}/SCRIPT_VERSION:-$VERSION}/g" macos/utils/logging.sh
sed -i '' "s/^## \[$VERSION\] - Unreleased/## [$VERSION] - $(date +%Y-%m-%d)/" CHANGELOG.md
git diff
git commit -S -am "chore: release $VERSION"
```

The app version (`MARKETING_VERSION`) is what the update check compares, so
it must equal the tag version. Build and tag this commit as it is on `main`
of `github.com/Opsek/opsek-hardening`: the build number is its short hash,
and the app links it to that repository.

### 2. Build the DMG

On the build machine, from a clean checkout of that commit, with no signing
variables set. Run it in a Terminal of the desktop session: `create-dmg`
sets the DMG window layout through Finder, and macOS asks once to let
Terminal control Finder.

```bash
macos/GUI/Tools/package-dmg.sh
```

In this mode the script:

1. refuses to run while no release key is pinned, or while the working tree
   has uncommitted changes;
2. regenerates the Xcode project with `xcodegen`;
3. archives the Release build, stamping the git short hash as the build
   number;
4. copies the app out of the archive without a Developer ID signature;
5. builds `macos/GUI/dist/OpsekHardening.dmg` with `create-dmg`;
6. skips notarization, runs `hdiutil verify` and writes
   `OpsekHardening.dmg.sha256`.

Copy `macos/GUI/dist/OpsekHardening.dmg` to `release/OpsekHardening.dmg` in
the repository on the signing Mac.

The script can also sign and notarize by itself, on a machine with Xcode and
the Developer ID identity: with `DEVELOPER_ID_APPLICATION` and
`DEVELOPMENT_TEAM` set it signs during the archive, and with
`NOTARY_APPLE_ID`, `NOTARY_TEAM_ID` and `NOTARY_PASSWORD` set it notarizes
and staples the DMG. It does not sign the DMG file itself.

### 3. Sign, notarize and staple

On the signing Mac, from the repository root. Store the notary credentials
once; `notarytool` asks for an app-specific password from appleid.apple.com:

```bash
xcrun notarytool store-credentials opsek-notary --apple-id <apple-id> --team-id <TEAMID>
```

Take the app out of the DMG, sign it with the hardened runtime and a secure
timestamp, and check it:

```bash
VERSION=1.0.0
IDENTITY="Developer ID Application: <Name> (<TEAMID>)"
mkdir -p release/app
hdiutil attach -nobrowse -readonly -mountpoint /tmp/opsek-dmg release/OpsekHardening.dmg
ditto "/tmp/opsek-dmg/Opsek Hardening.app" "release/app/Opsek Hardening.app"
hdiutil detach /tmp/opsek-dmg

codesign --force --options runtime --timestamp \
  --entitlements macos/GUI/App/Resources/OpsekHardening.entitlements \
  --sign "$IDENTITY" "release/app/Opsek Hardening.app"
codesign --verify --deep --strict --verbose=2 "release/app/Opsek Hardening.app"
plutil -extract CFBundleShortVersionString raw "release/app/Opsek Hardening.app/Contents/Info.plist"
```

The last command must print the release version. Build the DMG with the same
layout as `package-dmg.sh` (again from a Terminal of the desktop session),
sign it, notarize it and staple the ticket:

```bash
DMG="release/OpsekHardening-$VERSION.dmg"
create-dmg --volname "Opsek Hardening" --window-size 540 380 --icon-size 96 \
  --icon "Opsek Hardening.app" 140 190 --hide-extension "Opsek Hardening.app" \
  --app-drop-link 400 190 "$DMG" release/app
codesign --timestamp --sign "$IDENTITY" "$DMG"

xcrun notarytool submit "$DMG" --keychain-profile opsek-notary --wait
xcrun stapler staple "$DMG"
spctl --assess --type install --context context:primary-signature --verbose "$DMG"
hdiutil verify "$DMG"
```

`notarytool` must end with `status: Accepted`. If it is `Invalid`, read the
reasons with `xcrun notarytool log <submission-id> --keychain-profile opsek-notary`.
`spctl` must print `accepted` and `source=Notarized Developer ID`.

### 4. Write and sign SHA256SUMS

Connect one release YubiKey, then:

```bash
(cd release && shasum -a 256 "OpsekHardening-$VERSION.dmg" > SHA256SUMS)
"$(brew --prefix ykman)/libexec/bin/python3" tools/release/sign-sha256sums.py release/SHA256SUMS
```

The script reads the public key from the slot 9c certificate and refuses to
sign unless that key is in `publicKeysBase64`. It asks for the PIN, waits for
a touch, checks the signature against the public key, writes
`release/SHA256SUMS.sig`, and prints which pinned key signed. Options:
`--serial` to pick a YubiKey when several are connected, `--public-key` to
check against a PEM file instead of the certificate.

Check the result with the public key of the YubiKey that signed:

```bash
openssl dgst -sha256 -verify release-key-1.pem -signature release/SHA256SUMS.sig release/SHA256SUMS
(cd release && shasum -a 256 -c SHA256SUMS)
```

They must print `Verified OK` and `OpsekHardening-1.0.0.dmg: OK`.

### 5. Tag and publish

Create a signed tag on the release commit, push it to
`github.com/Opsek/opsek-hardening`, and publish the three files under their
exact names. `release/notes.md` holds the CHANGELOG entry of the version.

```bash
git tag -s "v$VERSION" -m "Opsek Hardening $VERSION"
git push origin "v$VERSION"
gh release create "v$VERSION" --repo Opsek/opsek-hardening --verify-tag \
  --title "Opsek Hardening $VERSION" --notes-file release/notes.md \
  "release/OpsekHardening-$VERSION.dmg" release/SHA256SUMS release/SHA256SUMS.sig
```

## Windows

The Windows installers ship in a later release, as
`OpsekHardening-<version>-win-x64.msi` and
`OpsekHardening-<version>-win-arm64.msi`. They are listed in the same
`SHA256SUMS` as the DMG and signed the same way. The Windows app accepts only
the MSI for its architecture.

## Checking a release by hand

Turn a pinned key into a PEM file, then check the signature and the
installer:

```bash
printf '%s' 'MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE...' \
  | openssl base64 -d -A | openssl pkey -pubin -inform DER -out release-key.pem
openssl dgst -sha256 -verify release-key.pem -signature SHA256SUMS.sig SHA256SUMS
shasum -a 256 -c SHA256SUMS --ignore-missing
```

The signature verifies under one of the two pinned keys.

## Lost or compromised YubiKey

1. Remove its key from both lists. If a replacement YubiKey is ready, run the
   key ceremony on it and add its key in the same change.
2. Publish a new release with those lists, signed with the other YubiKey.

Apps that have not installed that release still accept the removed key. When
the key was compromised, say so in the release notes.

A blocked PIN is reset with the PUK: `ykman piv access unblock-pin`.
