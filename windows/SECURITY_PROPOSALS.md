# Windows hardening backlog: baseline gap analysis

**Status:** product backlog (baseline gap analysis).  
**Audience:** product / security review (Opsek Security Windows GUI + `hardening-windows.ps1`).  
**Date:** 2026-09-16  
**Scope:** consumer / small-business Windows 11 **Home (Core)** and **Pro**. Full enterprise GPO/Intune fleets are out of band unless noted.

## 1. Sources of truth

| Source | Role | Link |
|--------|------|------|
| Microsoft Security Compliance Toolkit (Windows 11 24H2 Security Baseline) | Microsoft’s own recommended workstation posture | https://aka.ms/SCT |
| Microsoft security baselines guide | How baselines are meant to be applied | https://learn.microsoft.com/windows/security/operating-system-security/device-management/windows-security-configuration-framework/windows-security-baselines |
| Windows security features: edition / license matrix | What exists on Pro vs Enterprise (Credential Guard, BitLocker mgmt, ASR, …) | https://learn.microsoft.com/windows/security/licensing-and-edition-requirements |
| Microsoft Defender ASR rules reference | Rule GUIDs + Standard vs Audit rollout | https://learn.microsoft.com/defender-endpoint/attack-surface-reduction-rules-reference |
| CIS Microsoft Windows 11 Benchmark (Level 1) | Industry consensus “safe default” workstation controls | CIS workbench (licensed); Intune L1 catalogs mirror CIS 3.x / 4.x |
| Opsek Security today | 22 modules already shipped | `hardening-windows.ps1` / GUI `ModuleCatalog` |

**Method:** MS 24H2 baseline + CIS L1 = target. Subtract what Opsek Security already does. Keep only controls that work on Home and/or Pro without Active Directory, are auditable, and fit Recommended or Strict.

## 2. Already covered (do not re-propose)

UAC, Firewall, ASLR, SEHOP, Defender health + PUA, Windows Update, Memory Integrity, Credential Guard (check / edition-limited), Word macros, Screen timeout, LSA PPL, Secure Boot (check-only), SMBv1, Online accounts (check-only), Password on wake, File extensions, Copilot, OneDrive, Disk encryption (Pro BitLocker / Home Device Encryption gap), USB block, Secure DNS, Controlled Folder Access.

## 3. How to read each proposal

For every control below:

- **What:** plain-language definition of the setting / behavior.
- **Why:** attack class it reduces and why it belongs in a hardening product.
- **Baseline:** MS / CIS / Defender reference.
- **Opsek Security fit:** Recommended vs Strict, Home/Pro, Check/Apply sketch.

Priority: **P0** next wave · **P1** strong Recommended/Strict · **P2** Strict / higher friction · **P3** detect-only.

---

## 4. P0: High gain, low friction (Home + Pro)

### PROP-01: Disable LLMNR (Link-Local Multicast Name Resolution)

**What:** LLMNR is a fallback name-resolution protocol Windows uses on the local LAN when DNS fails (UDP 5355). Disabling it stops Windows from asking the whole subnet “who is `FILESERVER`?” via multicast.

**Why:** Attack tools such as Responder answer those broadcasts and capture NTLM authentication material (MITRE T1557). On a home or office Wi-Fi, a single compromised or malicious device can harvest hashes without exploiting a CVE. CIS L1 and Microsoft network hardening both expect multicast name resolution off. Cost is usually low: machines should use real DNS.

| Field | Value |
|-------|--------|
| Baseline | CIS L1 DNS Client “Turn off multicast name resolution”; MS network hardening |
| Check | `HKLM\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient\EnableMulticast` = `0` |
| Apply | Set DWORD `EnableMulticast` = `0` |
| Edition | Home, Pro |
| Profile | Recommended |
| Friction | Low (odd LAN discovery edge cases) |

### PROP-02: Disable NetBIOS over TCP/IP

**What:** NetBIOS-over-TCP (NBT) is the legacy name/service discovery stack (137/138/139). Setting adapters to “Disable NetBIOS over TCP/IP” removes that channel.

**Why:** Same family of attacks as LLMNR: NBT-NS poisoning and legacy SMB exposure. CIS L1 treats NetBIOS disable as a workstation control. Still useful on Windows 11 because many NICs leave NetBIOS enabled by default via DHCP.

| Field | Value |
|-------|--------|
| Baseline | CIS L1 / MSS NetBIOS guidance |
| Check | Per-adapter `TcpipNetbiosOptions` = `2` |
| Apply | WMI `SetTcpipNetbios(2)` on active adapters |
| Edition | Home, Pro |
| Profile | Strict (slightly more breakage than LLMNR alone) |
| Friction | Low–med (very old NetBIOS-only printers/NAS) |

### PROP-03: Disable Remote Assistance (solicited and unsolicited)

**What:** Windows Remote Assistance lets a helper view/control the desktop via invitation (“Easy Connect” / RA tickets). Policies cover help offered without a ticket (unsolicited) and help the user requests (solicited).

**Why:** It is a remote-control path outside modern MDM remote help. If left on, social engineering or malware can abuse the RA stack. CIS L1 disables both. Home users almost never need the built-in RA feature; support tools (Quick Assist with account, TeamViewer, etc.) are explicit choices.

| Field | Value |
|-------|--------|
| Baseline | CIS L1 Remote Assistance; MS baseline |
| Check | `fAllowToGetHelp` = `0`, `fAllowUnsolicited` = `0` under `HKLM\SYSTEM\CurrentControlSet\Control\Remote Assistance` |
| Apply | Set both to `0` |
| Edition | Home, Pro |
| Profile | Recommended |
| Friction | Low if RA is unused |

### PROP-04: Disable AutoAdminLogon

**What:** AutoAdminLogon makes Windows sign in a named account at boot without a password prompt. When enabled, the password is often stored under Winlogon in the registry.

**Why:** Anyone with physical access (or registry read rights) gets an interactive session and, historically, a recoverable password. CIS L1 requires AutoAdminLogon disabled. Kiosks that truly need autologon should use Assigned Access / Autologon tooling with eyes open, not a silent default.

| Field | Value |
|-------|--------|
| Baseline | CIS 18.5.1 L1 MSS AutoAdminLogon |
| Check | `Winlogon\AutoAdminLogon` ≠ `1` |
| Apply | Force `0`; clear `DefaultPassword` if present |
| Edition | Home, Pro |
| Profile | Recommended |
| Friction | None unless autologon was intentional |

### PROP-05: SmartScreen: warn and prevent bypass

**What:** Microsoft Defender SmartScreen checks downloads and app launches against reputation services and can block unmarked / known-bad content. “Prevent bypass” means the user cannot casually click through a warn.

**Why:** A large share of consumer malware still arrives as “invoice.exe” / cracked installers. SmartScreen is one of the few cloud-reputation controls available on Home without a third-party AV. CIS L1 and Microsoft expect SmartScreen enabled at a blocking posture, not merely advisory.

| Field | Value |
|-------|--------|
| Baseline | CIS L1 SmartScreen; MS Defender SmartScreen |
| Check | Explorer / policy SmartScreen enabled; level Block where applicable |
| Apply | Enable SmartScreen; set block / prevent-bypass |
| Edition | Home, Pro |
| Profile | Recommended |
| Friction | Low–med (extra prompts on rare legitimate unsigned tools) |

### PROP-06: Disable AutoRun / AutoPlay for non-volume media

**What:** AutoRun/AutoPlay can start programs or offer “open folder to view files” actions when USB sticks, optical media, or certain shares appear.

**Why:** Classic USB worm path (Autorun.inf). CIS and Microsoft baselines disable broad AutoRun so insertion of removable media never auto-executes. Users can still open files manually.

| Field | Value |
|-------|--------|
| Baseline | CIS L1; MS baseline AutoPlay |
| Check | `NoDriveTypeAutoRun` = `0xFF` (or equivalent policy) |
| Apply | Set NoDriveTypeAutoRun |
| Edition | Home, Pro |
| Profile | Recommended |
| Friction | Low |

---

## 5. P1: Recommended / Strict candidates

### PROP-07: Require SMB signing (client and server)

**What:** SMB signing cryptographically signs SMB packets so a middlebox cannot silently modify or relay a session. “Required” means unsigned SMB is refused.

**Why:** Without signing, NTLM/SMB relay (ntlmrelayx-class attacks) can hijack authentication to file shares. CIS L1 and MS baselines require signing. Trade-off: ancient NAS/printers that cannot sign will fail until replaced or exempted.

| Field | Value |
|-------|--------|
| Baseline | CIS L1 SMB signing; MS baseline |
| Check | LanmanWorkstation + LanmanServer `RequireSecuritySignature` = `1` |
| Apply | Set both to 1 |
| Edition | Home, Pro |
| Profile | Strict |
| Friction | Med (legacy NAS) |

### PROP-08: NTLM LmCompatibilityLevel = 5 (refuse LM / NTLMv1)

**What:** `LmCompatibilityLevel` controls which LAN Manager / NTLM dialects the host sends and accepts. Level **5** = send NTLMv2 only; refuse LM and NTLMv1.

**Why:** LM and NTLMv1 are trivially crackable relative to NTLMv2. Attackers prefer downgrade. CIS/MS credential hardening pushes level 5 on modern workstations. Breaks only very old appliances.

| Field | Value |
|-------|--------|
| Baseline | CIS / MS LM compatibility |
| Check | `HKLM\SYSTEM\CurrentControlSet\Control\Lsa\LmCompatibilityLevel` = `5` |
| Apply | Set to 5 |
| Edition | Home, Pro |
| Profile | Strict |
| Friction | Med |

### PROP-09: PowerShell Script Block Logging

**What:** When enabled, Windows logs the content of PowerShell script blocks (including de-obfuscated content) to the PowerShell operational log.

**Why:** Living-off-the-land attacks abuse PowerShell (T1059.001). Without script block logging, EDR/AV and forensic review see process start but not what ran. CIS L1 enables it. Detection value is high; user-visible friction is near zero (log size grows).

| Field | Value |
|-------|--------|
| Baseline | CIS L1 PowerShell Script Block Logging |
| Check | Policy `EnableScriptBlockLogging` = `1` |
| Apply | Enable Script Block Logging |
| Edition | Home, Pro |
| Profile | Strict (or Recommended if paired with log retention guidance) |
| Friction | Low (disk) |

### PROP-10: Disable Windows PowerShell 2.0 engine

**What:** PowerShell v2 is an optional Windows feature. It lacks modern AMSI integration and much of the v5 logging stack. Disabling the feature removes the downgrade runtime.

**Why:** Attackers intentionally call `powershell -Version 2` to bypass AMSI and script logging. Removing PS v2 closes that escape hatch. Standard CIS/MS hardening step; may need reboot.

| Field | Value |
|-------|--------|
| Baseline | CIS / MS (remove PS v2) |
| Check | Feature `MicrosoftWindowsPowerShellV2Root` disabled/absent |
| Apply | `Disable-WindowsOptionalFeature -Online -FeatureName MicrosoftWindowsPowerShellV2Root` |
| Edition | Home, Pro |
| Profile | Strict |
| Friction | Low (reboot possible) |

### PROP-11: Microsoft Defender ASR: Standard protection rules in Block

**What:** Attack Surface Reduction (ASR) rules are Defender policies that block specific high-risk behaviors (abusing vulnerable signed drivers, scraping LSASS, WMI event persistence, etc.). Microsoft groups three rules as **Standard protection** and recommends Block without a long pilot.

**Why:** These rules stop common post-exploitation techniques even when the file looks “signed” or lives inside Windows tooling. They complement UAC/LSA/HVCI already in Opsek Security. Full ASR catalogs are noisy; Standard-first is the MS-documented safe onboarding path.

| Rule | GUID | Why this rule |
|------|------|---------------|
| Block abuse of exploited vulnerable signed drivers | `56a863a9-875e-4185-98a7-b882c64b5ce5` | Blocks known-bad-but-signed drivers used for kernel footholds |
| Block credential stealing from LSASS | `9e6c4e1f-7d60-472f-ba1a-a39ef669e4b2` | Blocks Mimikatz-class LSASS reads (overlaps LSA PPL; still useful) |
| Block persistence through WMI event subscription | `e6db77e5-3df2-4cf1-b95a-636979351e5b` | Blocks fileless WMI persistence; Audit first if ConfigMgr-heavy |

| Field | Value |
|-------|--------|
| Baseline | MS ASR reference + deployment guide |
| Check | `Get-MpPreference` rule IDs/actions |
| Apply | `Add-MpPreference -AttackSurfaceReductionRules_Ids … -AttackSurfaceReductionRules_Actions Enabled` |
| Edition | Pro+ documented; on Home attempt and degrade with clear WARN |
| Profile | Strict (Standard Block); other ASR → Audit then Strict later |
| Friction | Low for Standard set |

### PROP-12: WDigest UseLogonCredential = 0

**What:** WDigest can keep reusable credentials in memory for HTTP Digest auth. `UseLogonCredential = 1` forces plaintext-equivalent material into LSASS.

**Why:** Credential dumping becomes trivial if WDigest is on. Microsoft and every modern hardening guide require it off (default on recent Windows, but malware/GPO can turn it back on). Cheap integrity check.

| Field | Value |
|-------|--------|
| Baseline | MS credential hardening |
| Check | `WDigest\UseLogonCredential` = `0` or absent |
| Apply | Set to 0 |
| Edition | Home, Pro |
| Profile | Recommended |
| Friction | None |

### PROP-13: Ensure Guest account is disabled

**What:** The built-in Guest account allows limited unauthenticated-style interactive use when enabled.

**Why:** Guest is a footgun on shared PCs and a CIS L1 local-account control. Should always be disabled on a hardened workstation.

| Field | Value |
|-------|--------|
| Baseline | CIS L1 local accounts |
| Check | Guest disabled |
| Apply | `Disable-LocalUser Guest` |
| Edition | Home, Pro |
| Profile | Recommended |
| Friction | None |

### PROP-14: Local account lockout policy

**What:** After N failed logons, Windows locks the account for a duration (threshold / duration / window via `net accounts`).

**Why:** Slows password spraying and local brute force on RDP-less but still interactive machines (and on any future remote path). CIS expects non-zero lockout. Does not replace a password manager; it raises attacker cost.

| Field | Value |
|-------|--------|
| Baseline | CIS / MS account policies |
| Check | lockout threshold ≥ 5, duration ≥ 15 |
| Apply | `net accounts /lockoutthreshold:5 /lockoutduration:15 /lockoutwindow:15` |
| Edition | Home, Pro |
| Profile | Strict |
| Friction | Low (user lockouts after typos) |

---

## 6. P2: Strict / higher friction

### PROP-15: Additional ASR rules (Audit → Block)

**What:** The rest of the ASR catalog (Office creating child processes, obfuscated scripts, advanced ransomware protection, executable content from email, etc.).

**Why:** Strong against Office-macro and script-heavy malware, but false positives need Event ID 1122 review. Microsoft: Audit first, then Block/Warn. Belongs in Strict after Standard rules (PROP-11) are stable.

### PROP-16: Harden Public firewall profile (inbound block + stealth)

**What:** Extend the existing Firewall module so the Public profile denies unsolicited inbound and enables stealth where appropriate.

**Why:** Laptops on café Wi-Fi should not expose LAN services. MS firewall baseline expects aggressive Public posture. Better as an enhancement of Firewall than a separate marketing checkbox.

### PROP-17: Disable Remote Registry service

**What:** The Remote Registry service allows remote reads/writes of the registry when running and permitted by firewall/permissions.

**Why:** Classic remote recon/persistence channel. CIS/MS service hardening disables it on workstations that do not need remote regedit.

### PROP-18: Disable mDNS (in addition to LLMNR)

**What:** Multicast DNS (Bonjour-style) resolves `.local` names on the LAN.

**Why:** Same poisoning class as LLMNR for some stacks. Useful Strict complement to PROP-01; validate per Windows build before Apply.

### PROP-19: BitLocker quality checks (Pro)

**What:** Beyond “protection on”, verify conversion state, protection state, recovery-protector presence and TPM protector presence. XTS-AES 128 is the current Microsoft baseline default and must not fail solely for using 128-bit keys.

**Why:** A fully encrypted volume can still be suspended and protected by a clear key. Reporting only conversion status creates a false sense of safety.

### PROP-20: Home Device Encryption: honest UI + Settings deep link

**What:** On Home, Windows exposes **Device Encryption**, not full BitLocker cmdlets. Opsek Security cannot reliably force it on via script; user completes it in Settings (often tied to Microsoft account / hardware entitlements).

**Why:** Leaving the disk unlocked makes every other control weaker after theft. Product must FAIL clearly when unprotected, offer `ms-settings:` deep link, and never report Apply success when still unlocked. Pro also uses a native manual flow in v1 until recovery-key handling has a dedicated design.

| Field | Value |
|-------|--------|
| Baseline | Product gap (Microsoft Settings path), not a GPO checkbox |
| Check | Protection actually on (current Check-DiskEncryption direction) |
| Apply | Native Windows settings only in v1 |
| Edition | Home and Pro |
| Profile | Implemented as check-only |
| Friction | Requires user / Microsoft account flow |

---

## 7. P3: Detect-only or wrong product shape

| ID | Control | What | Why we do not Apply in Opsek Security v1 |
|----|---------|------|----------------------------------|
| PROP-21 | Credential Guard enforce | VBS isolate secrets | MS: Enterprise/Education. Check + explain only on Pro/Home |
| PROP-22 | AppLocker / App Control for Business | Allow-list executables | Needs org signing policy; not a consumer one-click |
| PROP-23 | Windows LAPS | Rotate local admin password | Needs Entra/AD; audit readiness only |
| PROP-24 | Full SCT 24H2 LGPO pack | Hundreds of GPO settings | Wrong UX for a focused hardening GUI |
| PROP-25 | Secure Boot toggle | Firmware trust anchor | Already check-only |
| PROP-26 | Smart App Control | Cloud allow-list for apps | Often needs clean OEM state; detect only |

---

## 8. Suggested packaging in Opsek Security

| Profile | Add first |
|---------|-----------|
| **Recommended** | PROP-01 LLMNR, PROP-03 Remote Assistance, PROP-04 AutoAdminLogon, PROP-05 SmartScreen, PROP-06 AutoRun, PROP-12 WDigest, PROP-13 Guest |
| **Strict** | + PROP-02 NetBIOS, PROP-07 SMB signing, PROP-08 NTLM L5, PROP-09 PS Script Block Logging, PROP-10 PS v2 off, PROP-11 ASR Standard Block, PROP-14 lockout, PROP-17 Remote Registry |
| **GUI product** | PROP-20 Home Device Encryption deep link + copy |

## 9. Non-goals

- Replacing client EDR (CrowdStrike, Malwarebytes, etc.). Opsek Security hardens OS configuration; EDR remains complementary.
- Shipping the entire Microsoft SCT zip inside the app.
- Claiming scripted full-disk encryption on **Windows 11 Home**.
- Running destructive Strict modules on a personal Pro machine without the existing confirm gates.

## 10. Acceptance criteria for any new module

1. Check + Apply pair in `$Modules` and `ModuleCatalog`.
2. Edition gate documented (Home / Pro / Ent).
3. `-Audit` never mutates; `-Harden -Force` non-interactive.
4. Honest `changed: true|false`.
5. README row + VALIDATION Home/Pro cell.
6. No secrets, hostnames, or EDR vendor details in git.

## 11. Decided product TODO

**DiskEncryption:** Windows 11 **Pro** → BitLocker Apply OK. Windows 11 **Home** → Device Encryption via Microsoft/Settings only → indicator + deep link; never pretend Auto Harden succeeded.
