# Opsek Hardening

Opsek Hardening checks the security settings of a computer and fixes the weak
ones. It runs on macOS, Windows and Linux.

Hardening makes a lost, stolen or targeted device harder to break into. It
can't stop you from running malicious software yourself, so stay careful with
what you install and run.

## Get started

Open the guide for your system. Each guide tells you how to install Opsek
Hardening, scan, apply a profile and undo the changes.

| System | Guide | What you use |
|---|---|---|
| macOS 13 or later | [macOS guide](macos/README.md) | The app from the [latest release](https://github.com/Opsek/osk-device-hardening/releases/latest), or the scripts |
| Windows 11 | [Windows guide](windows/README.md) | The PowerShell script. The app ships in a later release, and you can build it from source |
| Debian, Ubuntu, Raspberry Pi OS, Fedora, RHEL, CentOS, AlmaLinux, Rocky Linux | [Linux guide](linux/README.md) | The scripts |

## How it works

Opsek Hardening works in three steps.

1. Scan. The app or the script reads your settings. It shows which ones
   pass and which ones fail. A scan changes no security setting. The Linux
   scripts have no scan. Their `--dry-run` option lists the changes instead.
2. Apply. You choose a profile, and Opsek Hardening changes the settings
   in that profile. In the apps, you can also choose single modules.
3. Undo. Each system undoes changes in its own way.
   - macOS: a restore point saves your settings before an apply. You
     restore it from the app or with its rollback script.
   - Windows: the app offers to create a System Restore point before an
     apply. The script creates none.
   - Linux: the scripts keep a copy of most configuration files they
     change. There is no one-step undo.

The apps run the checks and the changes of the scripts that you can run
yourself. They add no checks of their own.

## Profiles

| Profile | For | What to expect |
|---|---|---|
| Recommended | Most people | Turns on protections, and turns off risky features that most people don't use |
| Strict | People at higher risk | Adds controls that can get in the way of daily use. On a Mac, for example, it turns off Wi-Fi and Bluetooth |

The macOS and Linux scripts call the Strict profile `paranoid`. Each system
has a reference page that lists every change:
[macOS](macos/reference.md), [Windows](windows/reference.md) and
[Linux](linux/reference.md).

## Factory reset guides

If you think that a computer has malware, a factory reset is the surest way
to remove it. These guides tell you what to save, how to erase the computer,
and what to do after the reinstall:

- [Factory reset a Mac](docs/factory-reset-macos.md)
- [Factory reset Windows 11](docs/factory-reset-windows.md)
- [Factory reset Linux](docs/factory-reset-linux.md)

## Updates and privacy

The apps and scripts send no telemetry. The apps connect to the network only
after you click **Check for updates**. They keep an update only when an Opsek
release key signed its checksum.
[How the apps check an update](docs/update-verification.md) explains the
checks.

## Security audits

| Auditor | Date | Report |
|---|---|---|
| [Sigma Prime](https://sigmaprime.io/) | February 2026 | [PDF](audits/2026-02-sigma-prime.pdf) |

## Contribute and report problems

Pull requests are welcome. [SECURITY.md](SECURITY.md) explains how changes
are reviewed and signed, and how to report a vulnerability in private. For
other problems, open an issue.

Maintainers publish releases with [Release Opsek Hardening](docs/RELEASING.md).
The changes of each version are in [CHANGELOG.md](CHANGELOG.md).

## License

Copyright (C) 2025-2026 Opsek. Opsek Hardening is free software under the
[GNU General Public License v3](LICENSE) or any later version. It comes with
no warranty.
