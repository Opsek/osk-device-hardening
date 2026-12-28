# Release Opsek Hardening

This guide is for maintainers who publish releases on
`github.com/Opsek/osk-device-hardening`. It covers the release keys, the Apple
signing setup, a macOS release, and a lost YubiKey. To learn what the apps do
with the files you publish, read
[How the apps check an update](update-verification.md).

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
  Application certificate, its private key, and the notary credentials.
  [Set up Apple signing](#set-up-apple-signing) puts them there.

## Set up the release keys

Two release keys sign releases. Each key is an ECCP256 key in PIV slot 9c of
its own YubiKey 5. The private key never leaves the YubiKey. The apps accept
a signature from either key, so the loss of one YubiKey does not stop
releases.

The release key uses only the PIV application of the YubiKey. Passkeys,
one-time passwords, and OpenPGP keys on the same YubiKey stay as they are.

### Create the key on each YubiKey

Do these steps for YubiKey 1, then for YubiKey 2. Connect one YubiKey at a
time.

1. Check the YubiKey and its PIV application.

   ```bash
   ykman list --serials
   ykman piv info
   ```

   `ykman list --serials` must print one serial. Then act on the output of
   `ykman piv info`:

   - If it warns about the default PIN, PUK, and management key, and it lists
     no slot, PIV is unused. Go to step 2.
   - If it lists `Slot 9C`, use another YubiKey. Step 3 would replace the
     key in slot 9c.
   - If it lists other slots that you use, such as for smart card login,
     don't reset PIV. Keep your PIN and PUK in step 2.
   - If it lists keys that nobody needs, reset PIV. The reset erases every
     PIV key and certificate on the YubiKey.

     ```bash
     ykman piv reset
     ```

2. Set a new PIN, a new PUK, and a management key that the PIN protects. The
   PIN and the PUK have 6 to 8 characters each. The factory PIN is `123456`,
   and the factory PUK is `12345678`. Every signature asks for the PIN.
   Keep the new PIN and PUK offline.

   ```bash
   ykman piv access change-pin
   ykman piv access change-puk
   ykman piv access change-management-key --generate --protect
   ```

   If you kept your PIN and PUK in step 1, skip the first two commands. In
   that case, run the third command only if `ykman piv info` warns about the
   default management key.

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

## Set up Apple signing

Do these steps once on the signing Mac. Only the Account Holder of the Apple
Developer team can create a Developer ID certificate.

### Create the Developer ID certificate

1. Open Keychain Access, and select the **login** keychain in the sidebar.

   ```bash
   open -a "Keychain Access"
   ```

2. In the menu bar, choose **Keychain Access** > **Certificate Assistant** >
   **Request a Certificate from a Certificate Authority**.
3. Fill in the form with these values:

   - **User Email Address**: the email address of your Apple Developer
     account.
   - **Common Name**: a name for the key, such as `Opsek Developer ID`. Apple
     takes the name of the certificate from your account.
   - **CA Email Address**: leave it empty.
   - **Request is**: **Saved to disk**.

4. Click **Continue**, and save the `.certSigningRequest` file. Keychain
   Access adds the private key to the login keychain.
5. On developer.apple.com/account, open **Certificates, Identifiers &
   Profiles** > **Certificates**, and click **+**.
6. Under **Software**, select **Developer ID Application**, and click
   **Continue**.
7. If the page asks for a Developer ID Certificate Intermediary, select
   **G2 Sub-CA**.
8. Click **Choose File**, then select the `.certSigningRequest` file.
9. Click **Continue**, then click **Download**.
10. Double-click the downloaded `.cer` file. If macOS asks for a keychain,
    select **login**.
11. Check the signing identity.

    ```bash
    security find-identity -v -p codesigning
    ```

    The output must list `Developer ID Application: <Name> (<TEAMID>)`. Use
    this text as `IDENTITY` in
    [Sign, notarize and staple](#3-sign-notarize-and-staple).

    If the output lists no identity, and Keychain Access says that the
    certificate is not trusted, install the Developer ID G2 intermediate
    certificate from Apple. Then run the check again.

    ```bash
    curl -fsSLO https://www.apple.com/certificateauthority/DeveloperIDG2CA.cer
    open DeveloperIDG2CA.cer
    ```

12. Back up the certificate and its private key. In Keychain Access, open
    **login** > **My Certificates**. Right-click the certificate, and choose
    **Export**. Save a `.p12` file with a strong password, and keep it
    offline. Without the backup, a new signing Mac needs a new certificate.

### Store the notary credentials

`notarytool` sends each DMG to Apple with an app-specific password of your
Apple Account. The Apple Account needs two-factor authentication. The
password also gives access to the iCloud mail, contacts, and calendars of
that account, so keep it secret.

1. On account.apple.com, open **Sign-In and Security** > **App-Specific
   Passwords**.
2. Select **Generate an app-specific password**. Name the password
   `opsek-notary`, and copy it.
3. Store the credentials in the login keychain. Your Team ID is under
   **Membership details** on developer.apple.com/account.

   ```bash
   xcrun notarytool store-credentials opsek-notary --apple-id <apple-account-email> --team-id <TEAMID>
   ```

   Paste the app-specific password when `notarytool` asks for it.
   `notarytool` checks the credentials with Apple before it saves them. The
   commands in this guide read them by the name `opsek-notary`.

4. Check the stored credentials.

   ```bash
   xcrun notarytool history --keychain-profile opsek-notary
   ```

   The command must finish without an error. Before the first release, the
   list is empty.

If the password leaks, remove it on the **App-Specific Passwords** page. Then
do these steps again with a new password.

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
`github.com/Opsek/osk-device-hardening`, after the merge. The build number of the
app is the short hash of the commit. **Settings → Updates** links the hash to the commit on GitHub.
For a release build, set `OPSEK_RELEASE_TAG` to the tag you will publish in
step 5. The sidebar links to that release when the tag matches the app version.
Omit the tag for a development build to link to the source commit instead.

### 2. Build the DMG

Do this step on the build machine, from a clean checkout of the release
commit. Don't set any signing variables. Use a Terminal window of the desktop
session. `create-dmg` sets the window layout of the DMG through Finder, and
macOS asks once to let Terminal control Finder.

```bash
VERSION=1.0.0
OPSEK_RELEASE_TAG="v$VERSION" macos/GUI/Tools/package-dmg.sh
```

The script stops when no release key is pinned, or when tracked files have
uncommitted changes. It writes `macos/GUI/dist/OpsekHardening.dmg`, which
holds the app without a Developer ID signature and is not notarized.

Copy `macos/GUI/dist/OpsekHardening.dmg` to `release/OpsekHardening.dmg` in the
repository on the signing Mac.

### 3. Sign, notarize and staple

Do this step on the signing Mac, from the root of the repository. Before the
first release, do the steps in [Set up Apple signing](#set-up-apple-signing).

1. Take the app out of the DMG. Sign it with the hardened runtime and a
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

2. Build the DMG with the layout of `package-dmg.sh`, in a Terminal window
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
   gh release create "v$VERSION" --repo Opsek/osk-device-hardening --verify-tag \
   	--title "Opsek Hardening $VERSION" --notes-file release/notes.md \
   	"release/OpsekHardening-$VERSION.dmg" release/SHA256SUMS release/SHA256SUMS.sig
   ```

## Replace a lost or compromised YubiKey

1. Remove the key of that YubiKey from both lists, and from **Verify your
   download** in `README.md`. If a replacement YubiKey is ready, create its
   key and add it in the same change.
2. Publish a new release with those lists. Sign it with the other YubiKey.

Apps without that release accept the removed key. If the key was
compromised, say so in the release notes.

Three wrong PINs block PIV. If the PIN of a YubiKey is blocked, unblock it
with the PUK:

```bash
ykman piv access unblock-pin
```

Three wrong PUKs block the PUK too. After that, only `ykman piv reset` makes
PIV usable again, and the reset erases the release key. Replace the key of
that YubiKey with steps 1 and 2 of this section.
