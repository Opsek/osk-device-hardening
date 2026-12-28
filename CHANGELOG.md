# Changelog

This file lists the notable changes to Opsek Hardening. The format follows
[Keep a Changelog](https://keepachangelog.com), and the versions follow
[Semantic Versioning](https://semver.org).

## [1.1.0] - 2026-12-28

This release makes the macOS app easier to understand, and its results more
exact. The hardening steps for Linux and Windows stay the same.

### Added

- macOS app:
  - Every check opens to show what it does and why it matters, also when it
    passes.
  - Each tab starts with a short introduction, and each MDM setting has a
    plain description.
  - The app explains why it asks for Full Disk Access, and shows how to turn
    it on.
  - The version in the sidebar opens the release on GitHub.

### Changed

- macOS:
  - The default scan treats Wi-Fi as optional, so Wi-Fi has no effect on the
    score. Strict still turns it off.
  - A setting that the scan can't read shows as unknown. It counts neither as
    passed nor as failed.
  - The dashboard separates the fixes that the app can apply from the steps
    that you do by hand.
  - A custom MDM profile keeps the values of the preset that you start with.
    It used the Strict values, so one extra restriction also tightened the
    password policy.

### Fixed

- macOS:
  - The language that you choose in Settings applies to the whole app. The
    app stayed in English.
  - A scan that stops early doesn't replace the last score.
  - After an apply, the app lists the steps that failed and the steps to do
    by hand. It could show them as applied.
  - The app confirms a new restore point only after it finds the saved files.
  - A restore reports the files and settings that it couldn't bring back.
  - The app doesn't get stuck when it creates or deletes a restore point, or
    generates an MDM profile.

## [1.0.0] - 2026-12-09

The first public release contains the macOS app and the hardening scripts for
macOS, Windows and Linux. The source of the Windows app is in the repository.
Its signed installer comes in a later release.

### Added

- macOS app:
  - A security scan and a security score.
  - Recommended, Strict and custom hardening.
  - Restore points, with a restore in one click.
  - A builder for MDM configuration profiles.
  - A status icon in the menu bar.
- Windows app:
  - A security scan and a security score.
  - Recommended, Strict and custom hardening.
  - System Restore points, with a restore from the app.
- Both apps:
  - English, French, Spanish, Portuguese and German.
  - An update is accepted only if it matches the checksum list that an Opsek
    release key signed.
- Linux: `install.sh` installs a root-owned copy of the scripts in
  `/opt/opsek/linux`.

### Security

These changes fix the findings of the Auditware audit, and three issues that
were found during the fixes.

- macOS and Windows apps:
  - The macOS app starts elevated runs from an empty environment.
  - The Windows app loads only the PowerShell modules of the system. Its
    Release builds ignore .NET startup hooks.
  - Both apps run only the scripts that they ship with, from folders that
    only an administrator can change.
  - The audit results come from the elevated process itself, so a user
    process can't forge them.
- macOS app restore: a restore runs only the rollback scripts of
  root-owned restore points.
- macOS app MDM: the app takes a generated profile directly from the
  generator, not from a file that another process could replace.
- macOS and Linux scripts: the scripts refuse to run as root from a folder
  that a user can change. `install.sh` creates a root-owned copy to run
  instead.
- Linux SSH:
  - The scripts detect an sshd that `ssh.socket` starts.
  - The firewall and Fail2ban cover every port that sshd listens on.
  - `sshd -t` checks the new settings before sshd reloads.
  - The drop-in files of the distribution can't override the new settings.
- Windows script: the script exits with `1` when a module fails. An ASLR
  check that can't run gives a warning, not a pass.
- Updates:
  - Both apps download the installer themselves. They refuse it unless it
    matches the signed checksum list.
  - The name of the installer must carry the version of the release.
  - The apps accept a signature from either of two release keys.
- Repository: commits are signed, and pull requests are reviewed, as
  [SECURITY.md](SECURITY.md) describes.

### Fixed

- macOS:
  - The check for the stealth mode of the firewall reads the wording of
    current macOS versions.
  - The MDM profile doesn't claim to turn FileVault on. It only prevents a
    user from turning FileVault off.
  - When the scripts turn off Printer Sharing, the print service keeps
    running, so printing still works.
  - The MDM profiles allow apps from identified developers, as the scripts
    do. They allowed App Store apps only, which also blocked new versions
    of Opsek Hardening.
  - The Recommended MDM profile turns stealth mode on and asks for
    passwords of at least 14 characters, as the scripts do. It forced
    stealth mode off and asked for 12 characters.
  - The MDM profile doesn't set `DisableOverride` in the Gatekeeper
    payload. macOS reads that key only from another payload type, so it
    had no effect.
- Linux:
  - Hardening doesn't change the password expiry of existing accounts. A
    90-day maximum made an older password expire at once, and that blocked
    SSH key logins. The policy applies to new accounts.
  - On Debian and Ubuntu, `/etc/shadow` and `/etc/gshadow` keep the `shadow`
    group, so screen lockers can still check the password. On other
    distributions, they are `root:root 0000`.
  - Fail2ban starts with the Strict jail.
  - The Strict SSH port keeps its value across runs. It gets the SELinux
    label `ssh_port_t`.
  - The Strict profile skips a missing directory, and doesn't fail.
  - The scripts create `/var/log/sudo.log` before they set its owner and
    mode.
  - `--dry-run` doesn't change the SSH port cache or `sudoers`.
  - When `/tmp` or `/var/tmp` has its own line in `/etc/fstab`, the run
    finishes. An `awk` error in that step stopped the run before the kernel,
    Fail2ban, logging, permissions and `sudo` steps.
  - The account step keeps the login shell of an account that started the
    run with `sudo`, is in the `sudo`, `wheel`, or `admin` group, has a
    password, or has an SSH key. It set `nologin` on every account below UID
    1000 except root, admin accounts included. The range of system accounts
    comes from `/etc/login.defs`. The old shells are saved in `login-shells`
    in the backup folder of the run.
  - The scripts turn off SSH password login only when an account other than
    root has an SSH key. Without a key, the setting stays as it is, so a
    server that you reach with a password keeps its SSH access.
- Windows:
  - The screen timeout check reads the real values of `powercfg`.
  - The script turns on LSA protection and Credential Guard without the UEFI
    lock, so System Restore can undo them. For LSA protection, this works on
    Windows 11 22H2 and later.
  - The ASLR and SEHOP checks fail when the protection is turned off. They
    reported OK, so the hardening run didn't turn the protection back on.

### Changed

- The apps are renamed from Opsek Security to Opsek Hardening. The
  repository is [Opsek/osk-device-hardening](https://github.com/Opsek/osk-device-hardening).

[1.1.0]: https://github.com/Opsek/osk-device-hardening/releases/tag/v1.1.0
[1.0.0]: https://github.com/Opsek/osk-device-hardening/releases/tag/v1.0.0
