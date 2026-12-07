# Windows reference

This page lists the parameters of `hardening-windows.ps1`, the modules it
checks and fixes, and the files it writes. For the steps, see the
[Windows guide](README.md).

## Script parameters

| Parameter | Effect |
|---|---|
| `-Audit` | Checks the modules. Changes nothing |
| `-Harden` | Checks the modules, and fixes each module whose result is `FAIL` |
| `-Module <name>` | Runs one module. Without `-Audit`, it also fixes that module |
| `-Force` | Answers Yes to every question of `-Harden` |
| `-Json` | Adds one line of JSON for each event. The app reads these lines |

The script shows its help when you give neither `-Audit`, `-Harden` nor
`-Module`. It refuses `-Audit` and `-Harden` together.

## Exit codes

| Code | Meaning |
|---|---|
| `0` | Every module ran, and every fix held |
| `1` | A module failed, or the script stopped. The log names the failed modules |

The script stops with `1` when it doesn't run as administrator, when the
module name is unknown, or when you give both `-Audit` and `-Harden`.

## Modules

Use the name in the `-Module` column with `-Module`. The names are not case
sensitive. The app column gives the profile that includes the module. A
check-only module reports a result and changes nothing.

### Recommended

| Module | `-Module` | What `-Harden` changes |
|---|---|---|
| User Account Control | `UAC` | Asks before every elevation. Sets `ConsentPromptBehaviorAdmin` to `2` (Always notify) |
| Windows Firewall | `Firewall` | Turns on the Domain, Private and Public profiles. Blocks inbound connections on Public networks. Turns on the notification when an app is blocked |
| ASLR enforcement | `ASLR` | Turns on the system-wide ASLR settings `BottomUp`, `ForceRelocateImages` and `HighEntropy` when one of them is off |
| SEHOP enforcement | `SEHOP` | Turns on SEHOP, which protects exception handlers, when it is off |
| Defender health | `DefenderHealth` | When Microsoft Defender Antivirus is off, turns real-time protection on and blocks potentially unwanted apps. When only real-time protection is off, the result is `WARN`, and nothing changes |
| Windows Update service | `WindowsUpdate` | Sets the `wuauserv` service to start automatically, and starts it |
| Secure Boot | `SecureBoot` | Check only. Secure Boot is a firmware setting |
| SMBv1 protocol | `SMBv1` | Turns off the `SMB1Protocol` Windows feature. Takes effect after a restart |
| Online accounts | `OnlineAccounts` | Check only. Gives `WARN` for each local account that is a Microsoft account, a domain account or of unknown source |
| Password on wake | `PasswordOnWake` | Asks for the password when the PC wakes, on battery and plugged in. Sets a machine power policy |
| File extensions | `FileExtensions` | Sets `HideFileExt` to `0` in `HKLM\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced` |
| Windows Copilot and AI | `WindowsCopilot`, `Copilot` | Sets the `TurnOffWindowsCopilot` policy, and sets `IsCopilotAvailable` to `0` |
| Disk encryption | `DiskEncryption`, `BitLocker`, `DeviceEncryption` | Check only. Passes when the system drive is fully encrypted and protection is on. It never logs a recovery key |

### Strict

| Module | `-Module` | What `-Harden` changes |
|---|---|---|
| Memory integrity (HVCI) | `MemoryIntegrity`, `HVCI` | Turns on memory integrity. Needs a restart, CPU virtualization, and drivers that support it |
| Credential Guard | `CredentialGuard` | Turns on virtualization-based security and Credential Guard, without the UEFI lock. Needs a restart. Applies to Windows Enterprise and Education only. On other editions the result is `NA` |
| Office Word macros | `WordMacros` | Turns off Word macros without a notification (`VBAWarnings` = `4`) for each user profile on the PC. Applies to Office 16.0 |
| Screen timeout policy | `ScreenTimeout` | Turns the screen off after one minute, plugged in and on battery, in the active power plan |
| LSA protection | `LSAProtection`, `RunAsPPL` | Runs the Local Security Authority as a protected process. From Windows 11 22H2 (build 22621), sets `RunAsPPL` to `2`, without the UEFI lock. On older builds, sets `RunAsPPL` to `1`, with the UEFI lock, and System Restore can't undo it. Needs a restart |
| OneDrive | `OneDrive` | Asks, then uninstalls OneDrive. Then turns off OneDrive sync with the `DisableFileSyncNGSC` policy, even if you answer No. Files that are only online stay in OneDrive, but you can't open them from this PC. A System Restore doesn't install OneDrive again |
| USB device installation | `BlockUSB`, `USB` | Asks, then stops Windows from installing new removable devices (`DenyRemovableDevices`). New USB keyboards and mice can be blocked too |
| Secure DNS | `SecureDNS` | Asks, then sets the IPv4 DNS server of each connected adapter to Quad9 (`9.9.9.9`) only. It asks again for each adapter, and warns about VPN adapters. IPv6 DNS doesn't change |
| Controlled folder access | `CFA`, `ControlledFolderAccess` | Asks, then turns on Controlled folder access. Untrusted apps can't change files in protected folders. Apps you trust can be blocked too |

In the app, the Strict profile includes the Recommended modules. The app skips
Credential Guard on editions that don't support it.

## When the result is WARN

`-Harden` never changes a module whose result is `WARN`. These are the common
cases:

| Module | Cause of `WARN` |
|---|---|
| Windows Firewall | The notification when an app is blocked is off |
| Defender health | Real-time protection is off, but the antivirus is on |
| Memory integrity | Memory integrity is set, but it doesn't run. A restart is needed, or a driver blocks it |
| Credential Guard | CPU virtualization is off in the firmware |
| Secure Boot | The PC starts in legacy BIOS mode |
| Controlled folder access | Controlled folder access is in audit mode |
| Online accounts | A local account is a Microsoft account, a domain account or of unknown source |

## Files

| What | Where |
|---|---|
| Script logs | `%APPDATA%\Opsek Hardening\Logs\Windows_Hardening_<date>_<time>.log`. If the script can't create that folder, it uses `%TEMP%\Opsek Hardening\Logs` |
| App settings | `%APPDATA%\Opsek Hardening\settings.json` |
| App crash log | `%APPDATA%\Opsek Hardening\Logs\application-crash.log` |
| Updates that the app downloads | `%USERPROFILE%\Downloads` |

The app runs as administrator. If you approve it with another account, these
folders are in the profile of that account.
