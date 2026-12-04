# Opsek Hardening for macOS

Checks and hardens the security settings of a Mac running macOS 13 or later.
Use the app, or run the same scripts from Terminal. The app runs these
scripts and does not add checks of its own.

## The app

1. Download the DMG from the
   [latest release](https://github.com/Opsek/opsek-hardening/releases/latest)
   and drag **Opsek Hardening** into Applications.
2. Give it **Full Disk Access** in System Settings > Privacy & Security, so it
   can read the hardening logs and restore points. The app shows you how if
   access is missing.
3. Click **Run security scan**. The scan only reads settings.
4. On **Modules**, pick **Recommended**, **Strict** or your own selection, then
   apply. macOS asks for an administrator password. Before applying, the app
   offers to save a restore point. The default is to ask every time; you can
   change it in **Settings**.
5. To undo, open **Restore points** and restore the point saved before the
   apply.

The **MDM** tab builds a configuration profile (see [MDM profiles](#mdm-profiles)).
The app goes online only when you click **Check for updates**. It downloads
a new version only if it matches the checksum list signed with the Opsek
release key, then hands you the installer.

## The scripts

### Install

```bash
git clone https://github.com/Opsek/opsek-hardening.git
cd opsek-hardening/macos
sudo ./install.sh
```

`install.sh` copies the scripts to `/Library/Opsek/macos`, owned by root. Run
them from there. `main.sh` refuses to run as root from a folder your user
account can change, such as the clone, because any program running as you
could then slip code into a root run.

Run `sudo ./install.sh` again after you update the clone. To change settings,
edit `config/settings.conf` in the clone, then install again: each install
replaces the whole copy.

### Run

| Command | What it does |
|---|---|
| `sudo /Library/Opsek/macos/main.sh --checks-only` | Runs the security checks and changes nothing |
| `sudo /Library/Opsek/macos/main.sh --dry-run` | Shows what the Recommended profile would change |
| `sudo /Library/Opsek/macos/main.sh` | Applies the Recommended profile, after asking you to confirm |
| `sudo /Library/Opsek/macos/main.sh --paranoid` | Applies the Strict profile (called `paranoid` in the scripts) |
| `sudo /Library/Opsek/macos/main.sh --checks` | Applies, then checks |
| `sudo /Library/Opsek/macos/main.sh --snapshot-only` | Saves a restore point and changes nothing |

Add `--yes` to skip the confirmation. `--help` lists every option.

## What the profiles change

**Recommended**

| Area | What changes |
|---|---|
| Updates | Automatic checks, downloads and security updates for macOS and App Store apps |
| Sharing | Turns off Remote Apple Events, Internet Sharing, Printer Sharing and Bonjour advertising. Turning off Printer Sharing also stops the local print service, so printing can stop working |
| Firewall | Turns on the macOS firewall |
| Apps | Keeps Gatekeeper on and shows all file extensions. Safari stops opening downloaded files automatically, blocks pop-ups and Java, and warns about fraudulent sites |
| Login and lock | Screen saver after 20 minutes, no automatic login, no guest account, no password hints, login window message |
| Passwords | At least 14 characters with letters and numbers. The login keychain locks after 6 hours and on sleep |
| Disk and memory | Checks that FileVault is on. When the Mac sleeps for 2 hours, memory is written to disk and powered off |
| Privacy | Turns off Siri, dictation and sending diagnostics to Apple |
| Accounts and files | Root account stays disabled. Home folders become private to their owner |
| Logging and time | Turns on security auditing and network time |
| Certificates | Checks certificate revocation (OCSP and CRL) |

**Strict adds**

> **Before you apply Strict:** it turns off Wi-Fi and Bluetooth. A Mac that
> uses a Bluetooth keyboard or mouse, or reaches the network only over Wi-Fi,
> loses them. Keep a wired keyboard, mouse or network cable at hand to undo it.

| Area | What changes |
|---|---|
| Remote access | Turns off Screen Sharing, File Sharing, Remote Management, Remote Login (SSH), Wake for network access, and the HTTP and NFS servers |
| Firewall | Blocks all incoming connections. This breaks AirDrop and sharing |
| Wireless | Turns off Wi-Fi, Bluetooth and AirDrop |
| Login | Name-and-password login window, no fast user switching, admin password for system-wide settings, `sudo` asks for the password every time |
| Files | Other users can no longer write to files under `/usr/local` and `/Applications`. The guest home folder is removed |
| Privacy | Turns off Location Services, Spotlight suggestions and unneeded background services |
| Network | Turns off IPv6 on network interfaces |
| Logging | Keeps audit logs for 60 days or 10 GB, and logs package installs |
| Memory | Removes the FileVault key from memory on standby. Shows boot messages (verbose boot) |

## Undo

Every apply saves a restore point in
`/var/backups/macos_hardening/backup_<time>/`, with a rollback script inside.
Restore it from the app's **Restore points** tab, or run the script:

```bash
sudo /var/backups/macos_hardening/backup_<time>/rollback_hardening_<time>.sh
```

The rollback writes back the saved files and settings, then switches the
services and toggles back to how they were. A point saved with
`--snapshot-only` (**Create a point** in the app) records services and
toggles only, not settings files. Three things stay as they are, because
undoing them would weaken the Mac: the root account stays disabled,
tightened file permissions stay, and a removed guest home folder is not
created again. Restore points older than 30 days are deleted.

## Do these by hand

Apple offers no way for a script to turn these on:

- **FileVault**: System Settings > Privacy & Security > FileVault. Keep the
  recovery key somewhere safe.
- **Lock screen password**: in System Settings > Lock Screen, set "Require
  password after screen saver begins or display is turned off" to
  **Immediately**.
- **Lockdown Mode**: System Settings > Privacy & Security > Lockdown Mode, then
  restart. Useful if you may be targeted by spyware.
- **Advanced Data Protection** for iCloud: System Settings > your name >
  iCloud.

## MDM profiles

A configuration profile is a file that macOS enforces until you remove it.
It covers fewer controls than the scripts, so use both.

**Create one** in the app's **MDM** tab, or from your clone, without `sudo`:

```bash
./main.sh --generate-mdm                         # recommended
./main.sh --generate-mdm --mdm-profile paranoid  # strict
```

The file lands in `./mdm_profiles/`.

**Install it:** double-click the file, then open System Settings > General >
Device Management (on macOS 13: Privacy & Security > Profiles), check the
profile, and click **Install**.

Besides the settings in the app's list, the profile makes passwords expire
after 90 days and locks the account after 5 failed attempts (3 in Strict).
Strict also turns off iCloud Drive, iCloud Keychain and iCloud Photos sync.

**Check it before installing.** The app saves profiles in
`~/Library/Application Support/Opsek Hardening/mdm_profiles/`, and any program
running under your account could replace the file before you open it. Open it
right after you create it, and check it in System Settings before you click
Install:

- Its name is **Opsek Hardening (recommended)**, **(paranoid)** or **(custom)**.
- It contains only these kinds of settings: passwords, screen lock, FileVault,
  firewall, Gatekeeper, software updates, login window, restrictions (such as
  AirDrop, Bluetooth and Siri), Safari, and, in Strict, Cloudflare DNS over
  HTTPS.
- It never contains certificates, VPN or proxy settings. If you see any,
  don't install it.

macOS marks the profile as unverified because it isn't signed. That is
expected.

**Remove it** in System Settings > General > Device Management. macOS asks for
an administrator password.

## Files

| What | Where |
|---|---|
| Installed scripts | `/Library/Opsek/macos` |
| Restore points | `/var/backups/macos_hardening` |
| Script logs | `/var/log/macos_hardening_<time>.log` |
| MDM profiles made by the app | `~/Library/Application Support/Opsek Hardening/mdm_profiles` |
