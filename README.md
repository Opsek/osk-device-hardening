<p align="center">
	<img src="macos/GUI/App/Resources/Assets.xcassets/AppIcon.appiconset/Icon-128@2x.png" width="128" height="128" alt="Opsek Hardening icon">
</p>

<h1 align="center">Opsek Hardening</h1>

<p align="center">Scan and harden the security settings of macOS, Linux, and Windows devices.</p>

<p align="center">
	<a href="https://github.com/Opsek/osk-device-hardening/releases/latest"><img src="https://img.shields.io/github/v/release/Opsek/osk-device-hardening?style=flat&label=%F0%9F%9A%80%20release" alt="Latest release"></a>
	<a href="https://github.com/Opsek/osk-device-hardening/stargazers"><img src="https://img.shields.io/github/stars/Opsek/osk-device-hardening?style=flat&label=%E2%AD%90%20stars" alt="GitHub stars"></a>
	<img src="https://img.shields.io/badge/%F0%9F%92%BB%20systems-macOS%20%7C%20Linux%20%7C%20Windows-informational?style=flat" alt="Systems: macOS, Linux, and Windows">
	<a href="LICENSE"><img src="https://img.shields.io/badge/%F0%9F%93%9C%20license-GPL--3.0-blue?style=flat" alt="License: GPL-3.0"></a>
</p>

<p align="center">
	<img src="docs/images/macos-app.png" width="880" alt="The Opsek Hardening app on macOS, with the results of a security scan">
</p>

Opsek Hardening checks the security settings of a computer and fixes the weak
ones. Hardening makes a lost, stolen, or targeted device harder to break into.
It can't stop you from running malicious software yourself, so stay careful
with what you install and run.

## Quick start

None of these first steps changes a security setting. Each one shows what
Opsek Hardening checks or would change.

### macOS 13 or later

1. Download `OpsekHardening-<version>.dmg` from the
   [latest release](https://github.com/Opsek/osk-device-hardening/releases/latest).
2. Open the DMG, and drag **Opsek Hardening** into **Applications**.
3. Open **Opsek Hardening**, and click **Run security scan**.
4. Enter your administrator password.

### Linux

```bash
git clone https://github.com/Opsek/osk-device-hardening.git
cd osk-device-hardening/linux
sudo ./install.sh
sudo /opt/opsek/linux/main.sh --profile recommended --dry-run
```

The dry run lists the steps of the Recommended profile.

### Windows 11

Open PowerShell as administrator. Read the script before you run it.

```powershell
Invoke-WebRequest -Uri "https://raw.githubusercontent.com/Opsek/osk-device-hardening/main/windows/hardening-windows.ps1" -OutFile ".\hardening-windows.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File .\hardening-windows.ps1 -Audit
```

`-Audit` shows the result of each check.

## Guides

Each guide tells you how to install Opsek Hardening, scan, apply a profile,
and undo the changes.

| System | Guide | What you use |
|---|---|---|
| macOS 13 or later | [macOS guide](macos/README.md) | The app from the [latest release](https://github.com/Opsek/osk-device-hardening/releases/latest), or the scripts |
| Windows 11 | [Windows guide](windows/README.md) | The PowerShell script. The app ships in a later release, and you can build it from source |
| Debian, Ubuntu, Raspberry Pi OS, Fedora, RHEL, CentOS, AlmaLinux, Rocky Linux | [Linux guide](linux/README.md) | The scripts |

## Verify your download

Before you open the DMG, check it the way the app checks an update. Run these
commands in the folder of the DMG.

```bash
curl -LO https://github.com/Opsek/osk-device-hardening/releases/latest/download/SHA256SUMS
curl -LO https://github.com/Opsek/osk-device-hardening/releases/latest/download/SHA256SUMS.sig
for key in \
	MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEte0B2axf5BJG/wrhdHhC8x7bYDAiiCPdO3kjbMxBLN0oACAhpvyqdW1K/6D/XzG8JbMZ0bW+E788qxglk5ba9g== \
	MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEqneI7RvtTsG6kK/WwBfTtPk4Ary8LHygGMDsgCKaJZS+WUuuGpuwYephcQBeaq5kGHTnI0aj9iDI1lZz/Kfuvg==; do
	printf '%s' "$key" | openssl base64 -d -A | openssl pkey -pubin -inform DER -out release-key.pem
	openssl dgst -sha256 -verify release-key.pem -signature SHA256SUMS.sig SHA256SUMS && break
done
shasum -a 256 -c SHA256SUMS --ignore-missing
```

One of the two keys must print `Verified OK`. The last command must print
`OK` after the name of the DMG. The two keys are the release keys that the
apps trust. [How the apps check an update](docs/update-verification.md)
explains them.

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
