# 🛡️ Windows Hardening: README

This repository contains `hardening-windows.ps1`, a PowerShell script that audits and applies a set of Windows security hardening steps.

Key points:
- Two primary modes: **Audit** (non-destructive) and **Harden** (applies fixes).
- Modules are defined as Check/Apply pairs and registered in a `$Modules` registry.
- The script writes a timestamped log to `%APPDATA%\Opsek Hardening\Logs\Windows_Hardening_YYYYMMDD_HHMMSS_mmm.log`.

---

## 🚀 Usage

### ⚠️ Security Warning - Read First!
**Never execute scripts directly from the internet without review!** Always:
1. Download the script first
2. Review the code to understand what it does
3. Only execute after you've verified it's safe

Run PowerShell as Administrator :

```powershell
Invoke-WebRequest -Uri "https://raw.githubusercontent.com/Opsek/opsek-hardening/main/windows/hardening-windows.ps1" -OutFile ".\hardening-windows.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File .\hardening-windows.ps1 -Audit
```
---

## Modes and examples

- `-Audit`: Collects checks and reports statuses. No changes are made.
- `-Harden`: Applies remediation for modules reporting `FAIL`. Modules that require confirmation still prompt the user unless `-Force` is set.
- `-Force`: With `-Harden`, auto-answers Yes to confirmation prompts. The Opsek Hardening GUI passes `-Force` only after its own confirmation sheet.
- `-Module <NameOrAlias>`: Filters modules by exact Name or Alias (case-insensitive).
- Exit code: `0` when every module ran and every remediation held, `1` when a module failed with an error or its remediation did not take effect. The failed modules are listed at the end of the log.


```powershell
powershell -NoProfile -ExecutionPolicy Bypass

# Audit (no changes)
.\hardening-windows.ps1 -Audit

# Apply hardening changes (interactive confirms)
.\hardening-windows.ps1 -Harden

# Apply without prompts (GUI / automation)
.\hardening-windows.ps1 -Harden -Force

# Audit a specific module
.\hardening-windows.ps1 -Audit -Module "UAC"

```

![Demo](assets/windows_howto.gif)


## 🔧 Automated hardening commands


| Command | What we are doing | What it protects from | Edition Support |
|---------|------------------|------------------------|------------------|
| `Set-ItemProperty ... ConsentPromptBehaviorAdmin 2` | Force UAC to **Always Notify** | Prevents silent privilege escalation | All |
| `Set-NetFirewallProfile ...` | Enable Firewall (Domain, Public, Private) | Blocks unauthorized inbound/outbound traffic | All |
| `Set-ProcessMitigation ...` | Enable **DEP, ASLR, SEHOP** | Stops memory-based exploits | **Pro+** (skipped on Home) |
| `Set-MpPreference -PUAProtection Enabled` | Enable PUA protection | Blocks unwanted / malicious software | All |
| `Get-MpComputerStatus` | Verify Defender status | Detects if antivirus is disabled by GPO | All |
| `Set-Service wuauserv ...` | Ensure Windows Update is enabled | Protects against known vulnerabilities | All |
| `New-ItemProperty ... HypervisorEnforcedCodeIntegrity` | Enable **Memory Integrity** | Prevents kernel-level tampering | **Pro+** |
| `Get-BitLockerVolume` | Audit system-volume encryption, progress and protection state | Detects unprotected data at rest | All (Home: Device Encryption, Pro+: BitLocker) |
| `reg add ... DeviceGuard / LsaCfgFlags` | Enable **Credential Guard** (with CPU check) | Protects credentials from theft (Mimikatz, etc.) | **Enterprise / Education** (Home and Pro: reported as N/A and not applied) |
| `reg add ... VBAWarnings=4` | Disable Office Word macros | Blocks macro-based malware | All |
| `powercfg /change monitor-timeout-ac 1` | Set screen timeout to 1 min | Reduces risk from unattended sessions | All |
| `reg add ... RunAsPPL=1` | Enable **LSA Protection** (the check also accepts `2`, the Windows 11 default) | Protects LSASS from credential dumping | All |
| `Set-ItemProperty ... fDenyTSConnections=1` | Disable Remote Desktop | Prevents RDP brute force attacks | All |
| `Disable-WindowsOptionalFeature -FeatureName SMB1Protocol` | Disable SMBv1 | Blocks exploitation via WannaCry/EternalBlue | All |
| `Confirm-SecureBootUEFI` | Check Secure Boot (UEFI only) | Protects boot chain from tampering | **UEFI systems** |
| `Set-ItemProperty ... HideFileExt=0` | Enable file extension visibility | Improves detection of suspicious files | All |
| `Set-ItemProperty ... TurnOffWindowsCopilot` | Disable Windows Copilot / AI | Reduces telemetry & data collection | All |
| `reg add ... DisableFileSyncNGSC=1` | Disable OneDrive cloud sync | Prevents forced cloud integration | All |
| Uninstall OneDrive client | remove OneDrive | Reduces bloatware & background processes | All |


---

## 🧩 Optional (User-confirmed) Modules

| Command | What we are doing | What it protects from | Notes |
|---------|------------------|------------------------|-------|
| `reg add ... DenyRemovableDevices=1` | Block USB removable device installation | Prevents USB malware / BadUSB | May break legitimate USB usage |
| `Set-DnsClientServerAddress ... 9.9.9.9` | Set secure DNS (Quad9) | Protects from DNS hijacking/malicious resolvers | With validation test |
| `Set-MpPreference -EnableControlledFolderAccess Enabled` | Enable Controlled Folder Access | Blocks ransomware from encrypting user data | May block legitimate apps |


## ⚡ Reboot Requirements

The following changes require a **system reboot** to take effect:

- ✅ Memory Integrity (Device Guard)
- ✅ Credential Guard
- ✅ LSA Protection (RunAsPPL)
- ✅ SMBv1 disable
- ✅ Most registry-based Group Policies

**The script will prompt you to reboot at the end.** Plan accordingly!

---

## 🔍 Troubleshooting

### Script fails with "Administrator privileges required"
- Run PowerShell as Administrator (right-click → "Run as administrator")

### Disk Encryption reports FAIL
- On Home, open **Settings > Privacy & security > Device encryption**.
- On Pro, open the native BitLocker management interface.
- Read Microsoft's BitLocker overview: https://support.microsoft.com/windows/bitlocker-overview-44c0c61c-989d-4a69-8822-b95cd49b1bbf
- This release does not enable BitLocker automatically and never writes recovery keys to logs.

### Process mitigation fails on Home Edition
- This is expected. Home Edition doesn't support advanced process mitigation.
- The script automatically skips this with a message.

### DNS validation fails
- Check your internet connection
- Verify 9.9.9.9 (Quad9) is reachable in your network
- Check firewall rules for DNS (port 53)

### Credential Guard doesn't enable
- Check if CPU virtualization is enabled in BIOS
- Verify Windows edition is Enterprise or Education. Microsoft does not support Credential Guard on Pro or Home.
- Run: `systeminfo | findstr /C:"Hyper-V"`

## 📚 References

- [Windows Security Baselines (CIS)](https://www.cisecurity.org/benchmark/windows)
- [Microsoft Security Best Practices](https://docs.microsoft.com/en-us/security/)
- [BitLocker Deployment Guide](https://docs.microsoft.com/en-us/windows/security/information-protection/bitlocker/bitlocker-deployment-guide-planning)
- [Credential Guard](https://docs.microsoft.com/en-us/windows/security/identity-protection/credential-guard/credential-guard)
- [Windows Defender Guide](https://docs.microsoft.com/en-us/windows/security/threat-protection/microsoft-defender-antivirus/microsoft-defender-antivirus-in-windows-10)
- [Quad9 DNS](https://www.quad9.net/)
- [LSA Protection](https://docs.microsoft.com/en-us/windows-server/security/credentials-protection-and-management/configuring-additional-lsa-protection)

## 🖥️ Desktop app (GUI)

A WinUI 3 desktop app wrapping this script lives in [`GUI/`](GUI/README.md).
It runs the same audited script (audit and harden), streams live results
through the script's `-Json` output mode, and offers a System Restore
point before applying changes. The script remains fully usable on its
own; the `-Json` switch only adds machine readable event lines for the
app.
