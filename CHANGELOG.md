# Changelog

Notable changes to Opsek Hardening. The format follows
[Keep a Changelog](https://keepachangelog.com), and versions follow
[Semantic Versioning](https://semver.org).

## [1.0.0] - Unreleased

First public release: the macOS app, and the hardening scripts for macOS,
Windows and Linux. The Windows app is in the source tree; its signed
installer comes in a later release.

### Added

- **macOS app:**
  - security scan and score;
  - Recommended, Strict and custom hardening;
  - restore points with one-click restore;
  - MDM profile builder;
  - menu bar status.
- **Windows app:**
  - security scan and score;
  - Recommended, Strict and custom hardening;
  - System Restore points with in-app restore.
- **Both apps:**
  - English, French, Spanish, Portuguese and German;
  - an update is accepted only if it matches the checksum list signed with
    the Opsek release key.
- **Linux:** `install.sh` installs a root-owned copy of the scripts in
  `/opt/opsek/linux`.

### Security

These fix the findings of the Auditware audit, and three issues found while
fixing them.

- **macOS and Windows apps:**
  - The macOS app starts elevated runs from an empty environment. The
    Windows app loads only system PowerShell modules and ignores .NET
    startup hooks.
  - Both apps run only the scripts they ship with, from folders only an
    administrator can change.
  - Audit results come from the elevated process itself. A user process can
    no longer forge them.
- **macOS app restore:** a restore runs only rollback scripts from root-owned
  restore points.
- **macOS app MDM:** a generated profile comes straight from the generator, not
  from a file another process could swap.
- **macOS and Linux scripts:** they refuse to run as root from a folder a user
  can change. `install.sh` creates a root-owned copy to run instead.
- **Linux SSH:**
  - sshd started by `ssh.socket` is detected.
  - The firewall and Fail2ban cover every port sshd listens on.
  - New settings are checked with `sshd -t` before sshd reloads.
  - Distribution drop-in files can no longer override them.
- **Windows script:** it exits with `1` when a module fails. An ASLR check
  that cannot run is reported as a warning instead of a pass.
- **Updates:** both apps download the installer themselves and refuse it
  unless it matches the signed checksum list.
- **Repository:** commits are signed and pull requests are reviewed, as
  described in [SECURITY.md](SECURITY.md).

### Fixed

- **macOS:**
  - The firewall stealth check reads the wording used by current macOS.
  - The MDM profile no longer claims to turn FileVault on. It only prevents
    turning it off.
  - Turning off Printer Sharing keeps the print service running, so
    printing still works.
- **Linux:**
  - Hardening leaves the password expiry of existing accounts alone. Setting
    a 90-day maximum on an account with an older password expired it at
    once and blocked SSH key logins. The policy applies to new accounts.
  - `/etc/shadow` and `/etc/gshadow` keep the `shadow` group on Debian and
    Ubuntu, so screen lockers can still check the password. Elsewhere they
    are `root:root 0000`.
  - Fail2ban starts with the Strict jail.
  - The Strict SSH port keeps its value across runs and gets the SELinux
    `ssh_port_t` label.
  - Missing Strict directories are skipped instead of failing.
  - `/var/log/sudo.log` is created before its owner and mode are set.
  - `--dry-run` no longer changes the SSH port cache or `sudoers`.
- **Windows:**
  - The screen timeout check reads the real `powercfg` values.
  - LSA protection and Credential Guard are turned on without the UEFI
    lock, so System Restore can undo them (LSA protection from Windows 11
    22H2).

### Changed

- The apps are now called **Opsek Hardening** (formerly Opsek Security). The
  repository moved to [Opsek/opsek-hardening](https://github.com/Opsek/opsek-hardening).

[1.0.0]: https://github.com/Opsek/opsek-hardening/releases/tag/v1.0.0
