# Opsek Hardening for macOS

Opsek Hardening checks the security settings of a Mac and fixes the weak
ones. It runs on macOS 13 or later. You can use the app, or run the scripts in
Terminal. The app runs the checks and the changes of the scripts, and adds
none of its own.

The [macOS reference](reference.md) lists what each profile changes.

## Before you start

- You need an administrator account. Each scan and each apply asks for its
  password.
- Give Full Disk Access to the app, or to Terminal if you use the scripts.
  Without it, the checks and changes that use `systemsetup` can't run. These
  are Remote Login, Remote Apple Events and network time.
- Read the warnings about the Strict profile before you apply it:
  - Strict turns off Wi-Fi and Bluetooth. A Mac that uses a Bluetooth
    keyboard or mouse loses them. A Mac that reaches the network only over
    Wi-Fi goes offline. Keep a wired keyboard, mouse or network cable at hand
    to undo the change.
  - Strict turns off Remote Login (SSH) and Screen Sharing, and blocks all
    incoming connections. If you reach this Mac from another computer, you
    lose that access.

## Install the app

1. Download `OpsekHardening-<version>.dmg` from the
   [latest release](https://github.com/Opsek/osk-device-hardening/releases/latest).
2. Open the DMG, and drag **Opsek Hardening** into **Applications**.
3. Open **Opsek Hardening**.
4. If the app shows **Full Disk Access required**, click **Review**, and
   follow the steps.

### Check the DMG yourself

You can check the DMG before you open it, with the same checks as the app.

1. Download `SHA256SUMS` and `SHA256SUMS.sig` from the same release, to the
   folder of the DMG.

   ```bash
   curl -LO https://github.com/Opsek/osk-device-hardening/releases/latest/download/SHA256SUMS
   curl -LO https://github.com/Opsek/osk-device-hardening/releases/latest/download/SHA256SUMS.sig
   ```

2. Copy a release key from the `publicKeysBase64` list in
   `macos/GUI/Packages/Data/Sources/Data/Updates/ReleaseSigningKey.swift`.
   Use the file of the release tag. Convert the key to a PEM file.

   ```bash
   printf '%s' '<release key>' | openssl base64 -d -A | openssl pkey -pubin -inform DER -out release-key.pem
   ```

3. Check the signature, then the checksum of the DMG.

   ```bash
   openssl dgst -sha256 -verify release-key.pem -signature SHA256SUMS.sig SHA256SUMS
   shasum -a 256 -c SHA256SUMS --ignore-missing
   ```

The first command must print `Verified OK`. If it prints
`Verification failure`, try the other release key. The second command must
print `OK` after the name of the DMG.

## Scan your Mac

1. On **Dashboard**, click **Run security scan**.
2. Enter your administrator password.

The app shows a security score out of 100, and the result of each check. The
scan changes no security setting. Click any check to see what it does and why
it matters. To fix the failed checks, click the button that starts with
**Review**, such as **Review 3 fixes**. The app then opens **Modules** with the
available automatic changes selected. Several findings can share one module.
After you apply or restore settings, run a new scan to use the button again.

Wi-Fi is optional in the default scan. It has no effect on the score.
Strict can still turn it off. The pending updates check reads the cached
update count. It does not check automatic update preferences.

## Apply a profile

1. On **Modules**, click **Recommended** or **Strict**. To build your own set,
   click single modules. The app then shows **Custom**.
2. Click **Apply**.
3. If you selected every module, type `STRICT` to confirm.
4. In **Create a restore point before applying?**, click
   **With restore point**.
5. Click **Apply**. To see what would change first, click **Preview**.
6. Enter your administrator password.

The app shows **Apply complete**, or **Apply finished with warnings** if some
steps failed or need your attention. Only completed modules count as applied.
You can retry failed modules. Follow the manual steps for FileVault and the
lock screen in System Settings. Click **Run scan again** to update the score.
Some changes take effect only after a restart.

If you select **Don't ask again** in **Create a restore point before
applying?**, the app keeps your choice for every later apply. No setting in the app changes it
back. To reset every setting of the app, quit it and run this command:

```bash
defaults delete io.opsek.hardening io.opsek.hardening.settings
```

## Undo changes with a restore point

A restore point saves your settings before an apply. The points are in
`/var/backups/macos_hardening`. When you open **Restore points**, the app
deletes the points that are older than 30 days.

1. Open **Restore points**.
2. Click **Restore** next to the point that you saved before the apply.
3. In **Restore to this point?**, click **Restore**.
4. Enter your administrator password.
5. Restart the Mac. Some settings take effect only after a restart.

A restore doesn't undo every change. For example, the root account stays
disabled, and tightened file permissions stay. The
[macOS reference](reference.md#what-a-restore-doesnt-undo) lists the changes
that stay.

To save a restore point without an apply, click **Create a point**. This
point records the state of services and switches, such as the firewall,
sharing services, Wi-Fi and Bluetooth. It doesn't record settings files.

## Update the app

1. Open **Settings**, and click **Check for updates**.
2. If a new version is available, click **Download and verify**.

The app checks the signature of the release, saves the DMG in your Downloads
folder and opens it. Drag the new **Opsek Hardening** into **Applications**.
[How the apps check an update](../docs/update-verification.md) explains the
checks.

## Use the scripts

The scripts give the same checks and changes as the app, in Terminal.

### Install the scripts

```bash
git clone https://github.com/Opsek/osk-device-hardening.git
cd osk-device-hardening/macos
sudo ./install.sh
```

`install.sh` copies the scripts to `/Library/Opsek/macos`, owned by root.
Always run them from there. As root, `main.sh` refuses to run from a folder
that your account can change, such as the clone. Otherwise, any program that
runs as you could change the code that root runs.

To update the scripts, run `git pull` in the clone, then `sudo ./install.sh`
again. Each install replaces the whole copy.

If you also use the app, the app replaces `/Library/Opsek/macos` with its own
copy before each scan, apply or **Create a point**.

### Scan, preview and apply

1. Scan the Mac. The scan changes no security setting.

   ```bash
   sudo /Library/Opsek/macos/main.sh --checks-only
   ```

2. Preview the changes of a profile. Add `--paranoid` for the Strict profile.

   ```bash
   sudo /Library/Opsek/macos/main.sh --dry-run
   ```

3. Apply the profile. Add `--paranoid` for the Strict profile.

   ```bash
   sudo /Library/Opsek/macos/main.sh
   ```

4. When the script asks `Continue with hardening? (y/N)`, press `y`.
5. Restart the Mac.

The apply saves a restore point first, and prints its folder at the end. The
script exits with `0` even when some changes fail. Look for
`OPSEK_APPLY_FAILED` and for lines that start with `✗` in the output. The
[macOS reference](reference.md#command-line-options) lists every option.

### Undo with the rollback script

1. List the restore points.

   ```bash
   ls /var/backups/macos_hardening
   ```

2. Run the rollback script of the point. Replace `<time>` with the time in
   the folder name, in both places.

   ```bash
   sudo /var/backups/macos_hardening/backup_<time>/rollback_hardening_<time>.sh
   ```

3. Restart the Mac.

A folder without a rollback script holds no restore point. A scan with
`--checks-only` and a cancelled apply leave such a folder.

To save a restore point without an apply, run `main.sh` with `--snapshot-only`.

### Remove the scripts

The scripts have no uninstaller. Removing them doesn't undo any change, so run
a rollback first if you want the changes undone.

```bash
sudo rm -rf /Library/Opsek/macos
```

The restore points in `/var/backups/macos_hardening` and the logs in
`/var/log` stay.

## Create an MDM configuration profile

A configuration profile is a file that macOS enforces until you remove it.
Opsek Hardening generates an unsigned profile for one Mac. The profile covers
fewer settings than the scripts, and some of its values differ. The
[macOS reference](reference.md#mdm-profile-contents) lists them.

> **Warning:** the profile changes more than the scripts in some areas:
>
> - Passwords expire after 90 days. The account locks after 5 failed
>   attempts, or 3 in Strict.
> - Strict turns off iCloud Drive, iCloud Keychain and iCloud Photos.

> **Warning:** the app saves the profile in
> `~/Library/Application Support/Opsek Hardening/mdm_profiles/`. Any program
> that runs under your account can replace the file before you install it.
> Install the profile right after you generate it, and check it first.

1. Open **MDM**.
2. Click **Recommended** or **Strict**. To build your own set, click single
   payloads. The app then shows **Custom**.
3. Click **Generate**.
4. Click **Open in System Settings**.
5. Open the profile in **System Settings** > **General** >
   **Device Management**. On macOS 13, open **System Settings** >
   **Privacy & Security** > **Profiles**.
6. Check the profile. Its name must be **Opsek Hardening (recommended)**,
   **Opsek Hardening (paranoid)** or **Opsek Hardening (custom)**. It must
   contain no certificate, VPN or proxy setting. If it does, don't install
   it.
7. Click **Install**.

macOS marks the profile as unverified, because the profile is not signed.

To generate a profile with the scripts, run `main.sh` from the clone, without
`sudo`. The file goes to `macos/mdm_profiles/` in the clone.

```bash
./main.sh --generate-mdm
./main.sh --generate-mdm --mdm-profile paranoid
```

To install that file, double-click it, then continue from step 5.

To remove the profile, select it in **System Settings** > **General** >
**Device Management**, and click the minus button. macOS asks for an
administrator password.

## Change these settings yourself

The scripts don't turn these settings on. Turn them on in **System Settings**:

- FileVault: **Privacy & Security** > **FileVault**. Keep the recovery key
  in a safe place.
- Password after sleep: in **Lock Screen**, set
  **Require password after screen saver begins or display is turned off** to
  **Immediately**.
- Lockdown Mode: **Privacy & Security** > **Lockdown Mode**, then restart.
  Turn it on if you think that someone may target you with spyware.
- Advanced Data Protection for iCloud: your name > **iCloud**.

## Troubleshooting

| Problem | What to do |
|---|---|
| `ERROR: refusing to run as root from <folder>.` | Install the scripts with `sudo ./install.sh`, and run `/Library/Opsek/macos/main.sh` |
| `Permission denied` on `/var/log`, or `This script must be run with sudo privileges` | Run `main.sh` with `sudo` |
| `Run the installer with sudo` | Run `sudo ./install.sh` |
| The checks of Remote Login, Remote Apple Events or network time fail after an apply | Give Full Disk Access to the app or to Terminal, then apply again |
| The scan still reports issues after the Recommended profile | Some checks pass only after the Strict profile, or after you change a setting yourself. FileVault and the lock screen are examples |
| Wi-Fi or Bluetooth stays off after Strict | Restore the restore point that you saved before the apply |
| `This build cannot verify downloads, so it did not download the update.` | This build of the app has no release key. Download the DMG from the [releases page](https://github.com/Opsek/osk-device-hardening/releases) |
| `Invalid MDM profile` | Use `--mdm-profile recommended` or `--mdm-profile paranoid` |
