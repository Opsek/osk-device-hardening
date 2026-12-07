# Release Opsek Hardening

This guide is for maintainers who publish releases on
`github.com/Opsek/opsek-hardening`. It covers the release keys, a macOS
release, and a lost YubiKey. To learn what the apps do with the files you
publish, read [How the apps check an update](update-verification.md).

## What a release contains

The apps look for these exact file names and ignore every other file.

| File | Content |
|---|---|
| `OpsekHardening-<version>.dmg` | The macOS app, signed with the Developer ID certificate and notarized |
| `SHA256SUMS` | One `shasum -a 256` line for each installer of the release |
| `SHA256SUMS.sig` | An ECDSA P-256 signature over the SHA-256 of the exact bytes of `SHA256SUMS`, DER encoded |

`<version>` is the tag without the `v`. For the tag `v1.0.0`, the DMG is
`OpsekHardening-1.0.0.dmg`. Because the name carries the version, an
installer signed for one release can't be published again under a newer tag.

The Windows installers come in a later release. The Windows app accepts only
the MSI for its own architecture: `OpsekHardening-<version>-win-x64.msi` or
`OpsekHardening-<version>-win-arm64.msi`. List the MSI files in the same
`SHA256SUMS` as the DMG, and sign it the same way.

## Tools

- `ykman` and `openssl`. Install `ykman` with `brew install ykman`. The
  `openssl` of macOS works.
- Python with `yubikit`, for `tools/release/sign-sha256sums.py`. The Python
  of Homebrew's `ykman` has it:

   ```bash
   "$(brew --prefix ykman)/libexec/bin/python3"
   ```

- A build machine with macOS, Xcode 16, `xcodegen` and `create-dmg`. Install
  the last two with `brew install xcodegen create-dmg`. A virtual machine
  works.
- A signing Mac with the Command Line Tools (`codesign`, `notarytool` and
  `stapler`) and `create-dmg`. The login keychain must hold the Developer ID
  Application certificate and its private key.

## Set up the release keys

Two release keys sign releases. Each key is an ECCP256 key in PIV slot 9c of
its own YubiKey 5. The private key never leaves the YubiKey. The apps accept
a signature from either key, so the loss of one YubiKey does not stop
releases.

### Create the key on each YubiKey

Do these steps for YubiKey 1, then for YubiKey 2. Connect one YubiKey at a
time.

1. Skip this step on a new YubiKey. If the PIV application of the YubiKey
   was used before, reset it. The reset erases every PIV key and certificate
   on the YubiKey.

   ```bash
   ykman piv reset
   ```

2. Set a new PIN, a new PUK, and a management key that the PIN protects. The
   factory PIN is `123456`, and the factory PUK is `12345678`. Keep the new
   PIN and PUK offline.

   ```bash
   ykman piv access change-pin
   ykman piv access change-puk
   ykman piv access change-management-key --generate --protect
   ```

3. Generate the key in slot 9c. With these policies, every signature needs
   the PIN and a touch. Set `N` to the number of the YubiKey.

   ```bash
   N=1
   ykman piv keys generate --algorithm ECCP256 \
   	--pin-policy ALWAYS --touch-policy ALWAYS 9c release-key-$N.pem
   ```

4. Create a self-signed certificate in slot 9c. The signing script reads the
   public key from this certificate.

   ```bash
   ykman piv certificates generate --subject "CN=Opsek Hardening release key $N" \
   	--valid-days 3650 9c release-key-$N.pem
   ```

5. Export the public key. The `--verify` option checks it against the
   private key in the slot.

   ```bash
   ykman piv keys export --verify 9c release-key-$N.pem
   ykman piv info
   ```

   `ykman piv info` must show slot 9c with an ECCP256 key.

6. Convert the public key to base64 SubjectPublicKeyInfo DER.

   ```bash
   openssl pkey -pubin -in release-key-$N.pem -outform DER | openssl base64 -A; echo
   ```

   The output is one line of 124 characters. It starts with
   `MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE`.

Keep `release-key-1.pem` and `release-key-2.pem`. They hold only the public
keys, and you use them to check signatures.

### Pin the public keys in the apps

The apps trust only the keys in these two lists:

| App | File | List |
|---|---|---|
| macOS | `macos/GUI/Packages/Data/Sources/Data/Updates/ReleaseSigningKey.swift` | `publicKeysBase64` |
| Windows | `windows/GUI/src/OpsekHardening.Data/Updates/ReleaseSigningKey.cs` | `PublicKeysBase64` |

While a list is empty, the app refuses every update download. `package-dmg.sh`
refuses to build a DMG, and a Release build of `OpsekHardening.App` fails.
Debug builds and tests work with an empty list.

1. Add the two base64 lines to both lists, in the same order. Put the key of
   YubiKey 1 first.

   ```swift
   static let publicKeysBase64: [String] = [
   	"MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE...", // YubiKey 1
   	"MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE...", // YubiKey 2
   ]
   ```

   ```csharp
   public static readonly IReadOnlyList<string> PublicKeysBase64 =
   [
   	"MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE...", // YubiKey 1
   	"MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE...", // YubiKey 2
   ];
   ```

2. Run the tests of both apps.

   ```bash
   (cd macos/GUI/Packages/Data && swift test)
   (cd windows/GUI && dotnet test tests/OpsekHardening.Data.Tests)
   ```

   The tests fail if an entry is not a P-256 key, if a list holds a key
   twice, or if the two lists differ.

3. Commit the change.

## Publish a macOS release

Do these steps for each version. The examples use version 1.0.0.

### 1. Set the version

On `main`, set the version in the apps, the macOS scripts and
`CHANGELOG.md`. Then make a signed commit.

```bash
VERSION=1.0.0
sed -i '' "s/MARKETING_VERSION: \"[0-9.]*\"/MARKETING_VERSION: \"$VERSION\"/" macos/GUI/project.yml
sed -i '' "s/MARKETING_VERSION = [0-9.]*;/MARKETING_VERSION = $VERSION;/" \
	macos/GUI/OpsekHardening.xcodeproj/project.pbxproj
sed -i '' -e "s/^# Version: .*/# Version: $VERSION/" \
	-e "s/^readonly SCRIPT_VERSION=\"[0-9.]*\"/readonly SCRIPT_VERSION=\"$VERSION\"/" macos/main.sh
sed -i '' "s/SCRIPT_VERSION:=[0-9.]*}/SCRIPT_VERSION:=$VERSION}/" macos/config/settings.conf
sed -i '' "s/SCRIPT_VERSION:-[0-9.]*}/SCRIPT_VERSION:-$VERSION}/g" macos/utils/logging.sh
sed -i '' -E -e "s#<(Version|InformationalVersion)>[0-9.]*<#<\1>$VERSION<#" \
	-e "s#<(AssemblyVersion|FileVersion)>[0-9.]*<#<\1>$VERSION.0<#" windows/GUI/Directory.Build.props
sed -i '' "s/assemblyIdentity version=\"[0-9.]*\"/assemblyIdentity version=\"$VERSION.0\"/" \
	windows/GUI/src/OpsekHardening.App/app.manifest
sed -i '' "s/^## \[$VERSION\] - Unreleased/## [$VERSION] - $(date +%Y-%m-%d)/" CHANGELOG.md
git diff
git commit -S -am "chore: release $VERSION"
```

The update check compares the app version (`MARKETING_VERSION`) with the tag,
so the two must be equal.

Build and tag the commit as it is on `main` of
`github.com/Opsek/opsek-hardening`, after the merge. The build number of the
app is the short hash of the commit. The **About** section of the app
settings links that hash to the commit on GitHub.

### 2. Build the DMG

Do this step on the build machine, from a clean checkout of the release
commit. Don't set any signing variables. Use a Terminal window of the desktop
session. `create-dmg` sets the window layout of the DMG through Finder, and
macOS asks once to let Terminal control Finder.

```bash
macos/GUI/Tools/package-dmg.sh
```

The script stops when no release key is pinned, or when tracked files have
uncommitted changes. It writes `macos/GUI/dist/OpsekHardening.dmg`, which
holds the app without a Developer ID signature and is not notarized.

Copy `macos/GUI/dist/OpsekHardening.dmg` to `release/OpsekHardening.dmg` in the
repository on the signing Mac.

### 3. Sign, notarize and staple

Do this step on the signing Mac, from the root of the repository.

1. Store the notary credentials. You do this once. `notarytool` asks for an
   app-specific password, which you create on appleid.apple.com.

   ```bash
   xcrun notarytool store-credentials opsek-notary --apple-id <apple-id> --team-id <TEAMID>
   ```

2. Take the app out of the DMG. Sign it with the hardened runtime and a
   secure timestamp, and check it.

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

   The last command must print the release version.

3. Build the DMG with the layout of `package-dmg.sh`, in a Terminal window
   of the desktop session. Then sign the DMG, notarize it and staple the
   ticket.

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

   `notarytool` must end with `status: Accepted`. If the status is
   `Invalid`, get the reasons with
   `xcrun notarytool log <submission-id> --keychain-profile opsek-notary`.
   `spctl` must print `accepted` and `source=Notarized Developer ID`.

### 4. Write and sign SHA256SUMS

1. Connect one release YubiKey.
2. Write the checksum file and sign it.

   ```bash
   (cd release && shasum -a 256 "OpsekHardening-$VERSION.dmg" > SHA256SUMS)
   "$(brew --prefix ykman)/libexec/bin/python3" tools/release/sign-sha256sums.py release/SHA256SUMS
   ```

   The script reads the public key from the certificate in slot 9c. It
   refuses to sign when that key is not in `publicKeysBase64`. It asks for
   the PIN and waits for a touch. Then it checks the signature, writes
   `release/SHA256SUMS.sig` and prints which pinned key signed.

   When more than one YubiKey is connected, select one with
   `--serial <serial>`. To check the signature against a PEM file instead of
   the certificate, add `--public-key <file>`.

3. Check the result with the public key of the YubiKey that signed.

   ```bash
   openssl dgst -sha256 -verify release-key-1.pem -signature release/SHA256SUMS.sig release/SHA256SUMS
   (cd release && shasum -a 256 -c SHA256SUMS)
   ```

   The commands must print `Verified OK` and `OpsekHardening-1.0.0.dmg: OK`.

### 5. Tag and publish

1. Copy the `CHANGELOG.md` entry of the version to `release/notes.md`.

   ```bash
   awk -v v="$VERSION" '$0 ~ "^## \\[" v "\\]" {f=1; next} /^## \[/ {f=0} /^\[[^]]+\]: / {f=0} f' \
   	CHANGELOG.md > release/notes.md
   ```

2. Create a signed tag on the release commit, and push the tag.

   ```bash
   git tag -s "v$VERSION" -m "Opsek Hardening $VERSION"
   git push origin "v$VERSION"
   ```

3. Publish the release with the three files, under their exact names.

   ```bash
   gh release create "v$VERSION" --repo Opsek/opsek-hardening --verify-tag \
   	--title "Opsek Hardening $VERSION" --notes-file release/notes.md \
   	"release/OpsekHardening-$VERSION.dmg" release/SHA256SUMS release/SHA256SUMS.sig
   ```

## Replace a lost or compromised YubiKey

1. Remove the key of that YubiKey from both lists. If a replacement YubiKey
   is ready, create its key and add it in the same change.
2. Publish a new release with those lists. Sign it with the other YubiKey.

Apps without that release accept the removed key. If the key was
compromised, say so in the release notes.

If the PIN of a YubiKey is blocked, unblock it with the PUK:

```bash
ykman piv access unblock-pin
```
