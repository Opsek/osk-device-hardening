# How the apps check an update

The macOS and Windows apps of Opsek Hardening can download their own updates.
They keep an installer only when its checksum is in a list that an Opsek
release key signed. This page explains what the apps check, and why.
Maintainers publish releases with [Release Opsek Hardening](RELEASING.md).

## When the apps connect to the network

The apps connect to the network only when you click **Check for updates** in
**Settings** > **Updates**. They then ask the GitHub API for the latest
release of `Opsek/osk-device-hardening`. They send no telemetry.

The app compares the version of the release with its own version. It offers
**Download and verify** only when the release is newer.

## What the app checks before it keeps an installer

When you click **Download and verify**, the app does these checks in order:

1. It reads the version from the release tag. The tag `v1.2.3` gives the
   version `1.2.3`.
2. It looks for the one installer name that this version allows. The macOS
   app looks for `OpsekHardening-1.2.3.dmg`. The Windows app looks for
   `OpsekHardening-1.2.3-win-x64.msi` or `OpsekHardening-1.2.3-win-arm64.msi`,
   for the architecture of the PC.
3. It downloads `SHA256SUMS` and `SHA256SUMS.sig`. The signature must verify
   under one of the release keys that are built into the app.
4. It checks that `SHA256SUMS` lists the installer name exactly once.
5. It downloads the installer and compares its SHA-256 with the line in
   `SHA256SUMS`.
6. It saves the installer in your Downloads folder. The macOS app opens the
   DMG. The Windows app shows the file in File Explorer.

If a check fails, the app shows the reason and keeps no file. It never gives
you a link to an installer that failed a check.

The macOS app marks the saved DMG as a download from the internet. macOS then
checks the Developer ID signature and the notarization of the DMG when you
open it. To run the same checks yourself on a DMG, follow
[Check the DMG yourself](../macos/README.md#check-the-dmg-yourself).

## Why the installer name carries the version

The signature covers `SHA256SUMS`, and `SHA256SUMS` names each installer with
its version. An installer that was signed for version 1.2.3 can't pass the
check under the tag of a later version. So an attacker who controls the
release page can't serve an old installer, with known problems, as a new
release.

## Why there are two release keys

Each release key is on its own YubiKey, and its private key never leaves
that YubiKey. The apps accept a signature from either key. If one YubiKey is
lost, the maintainers sign with the other one, and they publish a release
that removes the lost key.

An app without that release accepts the removed key. So when a release says
that it removes a key, update the app.

## Where the keys are

Each app has the list of public keys in its source code:

| App | File |
|---|---|
| macOS | `macos/GUI/Packages/Data/Sources/Data/Updates/ReleaseSigningKey.swift` |
| Windows | `windows/GUI/src/OpsekHardening.Data/Updates/ReleaseSigningKey.cs` |

The two lists are identical, and the tests of each app compare them. If a
list is empty, or holds an entry that is not a P-256 public key, the app
refuses every download.
