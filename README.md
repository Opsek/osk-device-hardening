# Opsek Hardening

Opsek Hardening checks the security settings of a computer and fixes the weak
ones. It runs on macOS, Windows and Linux: as a desktop app on macOS and
Windows, and as scripts on all three.

It makes a lost, stolen or targeted device harder to break into. It cannot
stop you from running malicious software yourself, so stay careful with what
you install and run.

## Get started

| System | App | Scripts | Factory reset guide |
|---|---|---|---|
| macOS 13 or later | [Latest release](https://github.com/Opsek/opsek-hardening/releases/latest) | [macos/](macos/) | [Reset a Mac](macos/factory-reset-macos.md) |
| Windows 11 | In a later release ([build it yourself](windows/GUI/README.md)) | [windows/](windows/) | [Reset Windows](windows/factory-reset-windows.md) |
| Linux: Debian, Ubuntu, Fedora, RHEL, CentOS, Alma, Rocky | None | [linux/](linux/) | [Reset Linux](linux/factory-reset-linux.md) |

## How it works

1. **Check.** The app or script reads your settings and shows what passes and
   what fails. Nothing changes.
2. **Apply.** Pick a profile. **Recommended** suits most people. **Strict**
   adds tighter controls that can get in the way of daily use, for people at
   higher risk. In the apps you can also pick single controls. The macOS and
   Linux scripts call Strict `paranoid`.
3. **Undo.** On macOS and Windows the app offers to save a restore point
   before it changes anything, and you can roll back to it later. The macOS
   scripts always save one. On Linux the scripts keep a copy of most
   configuration files they change, but there is no one-step undo.

Each system's README lists what the profiles change.

## Privacy

The apps and scripts collect no telemetry. The apps go online only when you
click **Check for updates**, and they accept an update only if it matches the
checksum list signed with the Opsek release key.

## Security audits

| Auditor | Date | Report |
|---|---|---|
| [Sigma Prime](https://sigmaprime.io/) | February 2026 | [PDF](audits/2026-02-sigma-prime.pdf) |

## Contributing and reporting problems

Pull requests are welcome. [SECURITY.md](SECURITY.md) explains how changes
are reviewed and signed, and how to report a vulnerability privately. Open a
regular issue for anything else.

## License

Copyright (C) 2025-2026 Opsek. Free software under the
[GNU General Public License v3](LICENSE) or any later version, with no
warranty.
