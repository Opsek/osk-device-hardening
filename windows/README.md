# Opsek Hardening for Windows

Checks and hardens the security settings of a Windows 11 PC. Use the app, or
run the same PowerShell script yourself. The app runs this script and does
not add checks of its own.

## The app

The signed installer comes in a later release. Until then, build the app
from source ([GUI/README.md](GUI/README.md)) or use the script below.

1. Start the app. It runs as Administrator, so Windows asks for approval each
   time it starts.
2. Click **Run security scan**. The scan only reads settings.
3. On **Modules**, pick **Recommended**, **Strict** or your own selection, then
   apply. Before applying, the app offers to create a System Restore point.
   The default is to ask every time; you can change it in **Settings**.
4. To undo, open **Restore points** and restore the point created before the
   apply. Windows restarts to do it.

The app goes online only when you click **Check for updates**. It downloads
a new version only if it matches the checksum list signed with the Opsek
release key, then hands you the installer.

## The script

Run these in PowerShell as Administrator. Read the script before you run it:
it changes system settings.

```powershell
Invoke-WebRequest -Uri "https://raw.githubusercontent.com/Opsek/opsek-hardening/main/windows/hardening-windows.ps1" -OutFile ".\hardening-windows.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File .\hardening-windows.ps1 -Audit
```

| Command | What it does |
|---|---|
| `-Audit` | Checks every module and changes nothing |
| `-Harden` | Fixes every module that fails, including the Strict ones below. USB, DNS and Controlled folder access ask first. OneDrive asks before uninstalling |
| `-Harden -Force` | Same, without the questions |
| `-Module <name>` | Limits the run to one module, for example `-Audit -Module UAC` or `-Harden -Module Firewall` |

The script saves no restore point. Use the app, or create one in System
Restore before you run `-Harden`.

`-Audit` always exits with `0`. `-Harden` exits with `1` when a fix failed,
was declined, or can't be made by a script (Secure Boot, disk encryption).
The log lists those modules at the end. Logs go to
`%APPDATA%\Opsek Hardening\Logs`.

## What it changes

**Recommended**

| Module (`-Module` name) | What it does |
|---|---|
| User Account Control (`UAC`) | Asks before every elevation (Always Notify) |
| Windows Firewall (`Firewall`) | Turns on all firewall profiles and blocks inbound connections on public networks |
| ASLR (`ASLR`) | Turns memory layout randomization back on if it was switched off |
| SEHOP (`SEHOP`) | Turns on exception handler overwrite protection |
| Defender health (`DefenderHealth`) | Turns Microsoft Defender real-time protection back on if it is off, and blocks potentially unwanted apps |
| Windows Update (`WindowsUpdate`) | Keeps the update service enabled |
| Secure Boot (`SecureBoot`) | Checks that Secure Boot is on. It is a firmware setting, so the script cannot turn it on |
| SMBv1 (`SMBv1`) | Removes the old SMBv1 file-sharing protocol |
| Online accounts (`OnlineAccounts`) | Reports Microsoft account sign-ins that sync data off the PC |
| Password on wake (`PasswordOnWake`) | Requires the password when the PC wakes up |
| File extensions (`FileExtensions`) | Shows file extensions, so a disguised program stands out |
| Windows Copilot (`Copilot`) | Turns off Copilot and related AI features |
| Disk encryption (`DiskEncryption`) | Checks that the system drive is encrypted. Turn encryption on yourself (below) |

**Strict adds**

| Module (`-Module` name) | What it does |
|---|---|
| Memory integrity (`HVCI`) | Protects the kernel against untrusted drivers. Needs virtualization support, and old drivers can block it |
| Credential Guard (`CredentialGuard`) | Isolates work (domain) credentials. Enterprise and Education only. Locked in the firmware: System Restore can't undo it |
| LSA protection (`LSAProtection`) | Runs the Windows login process as a protected process. Locked in the firmware: System Restore can't undo it |
| Word macros (`WordMacros`) | Turns off Word macros for every user |
| Screen timeout (`ScreenTimeout`) | Turns the screen off after one minute |
| OneDrive (`OneDrive`) | Turns off OneDrive sync, and asks before uninstalling it. Files kept only online stay in OneDrive but can't be opened from this PC. A System Restore does not reinstall it |
| USB devices (`USB`) | Stops Windows from installing new removable devices. This can include USB keyboards and mice |
| Secure DNS (`SecureDNS`) | Uses Quad9 (9.9.9.9), which blocks known malicious domains |
| Controlled folder access (`CFA`) | Stops untrusted apps from changing your documents. Can block apps you trust |

Memory integrity, Credential Guard, LSA protection and SMBv1 take effect after
a restart.

## Do these by hand

- **Disk encryption.** On Windows Home, turn on **Settings > Privacy & security
  > Device encryption**. On Pro, use BitLocker. Store the recovery key away from
  the PC. The script never turns encryption on and never logs recovery keys.
- **Secure Boot.** Turn it on in the UEFI firmware settings.

## Troubleshooting

| Problem | What to do |
|---|---|
| "Run as Administrator." | Start PowerShell with **Run as administrator** |
| Credential Guard does not turn on | It needs Enterprise or Education and CPU virtualization turned on in the firmware |
| Memory integrity does not turn on | Update or remove the drivers that Windows Security lists as incompatible |
| Secure DNS check fails | The check passes only when 9.9.9.9 is the DNS server of the network adapter in use |

## Building the app

See [GUI/README.md](GUI/README.md).
