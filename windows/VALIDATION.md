# Windows GUI / script validation journal

Date: 2026-09-17  
Budget: under 3 hours.  
Rules:
- **Pro (personal):** soft / Audit only. Do not Harden BitLocker, OneDrive uninstall, CFA, or USB block.
- **Home (lab VM):** full Harden OK after hypervisor snapshot.

Legend:
- **Mode**: Auto (Opsek Security Apply), Semi (Opsek Security + manual step), Manual (check-only / firmware)
- **Result**: Pass / Fail / Skip / N/A / AuditOnly
- **Path**: CLI = `hardening-windows.ps1`; GUI = WinUI unpackaged app

## Environment

| | Home lab | Pro personal |
|--|----------|--------------|
| Edition | Windows 11 Home (Core), 25H2 | Windows 11 Pro |
| Role | Aggressive Harden + GUI launch | Soft Harden / Audit only |
| Display | VMware SVGA 3D (see GUI launch note) | Physical (Intel Arc) |
| Network prep | Static IPv4, IPv6 off, DNS 1.1.1.1 + 9.9.9.9 | Untouched |
| Snapshot | Hypervisor snapshot **before** Harden | None (no destructive Strict) |
| App build tested | `Desktop\Opsek Security` unpackaged self-contained x64, `requireAdministrator` | Same artefact family on Pro earlier |

Secrets (passwords, IPs, hostnames, account names) stay out of this file.

## Script contract checks (CLI)

| Check | Home | Pro | Notes | Date |
|-------|------|-----|-------|------|
| `-Audit -Json` streams events | Pass | Pass | GUI parser consumes this | 2026-09-16 |
| `-Harden -Force` no `Read-Host` hang | Pass | Pass (soft modules only) | DiskEncryption is now check-only and never enables BitLocker from bulk Apply | 2026-09-17 |
| `applied` + `changed: true\|false` honesty | Pass | Pass | No-op / declined paths return `changed:false` | 2026-09-16 |
| `Join-String` removed (PS 5.1) | Pass | Pass | OnlineAccounts path uses `-join` | 2026-09-16 |
| DiskEncryption checks only the OS volume and requires protection on | Pass | Pass | Home: fully decrypted. Pro: fully encrypted but protection suspended. Reconfirmed 2026-09-18 | 2026-09-18 |
| DiskEncryption Harden is a no-op with Microsoft docs URL in log | Pass | Pass | `changed:false` on Home and Pro; log includes BitLocker overview support URL | 2026-09-18 |
| DiskEncryption GUI Microsoft instructions (localized) | Pass | Pass | Domain tests 27/27 then 31/31; publish to `Desktop\Opsek Security` on Home+Pro | 2026-09-18 |
| DiskEncryption Open Windows settings deep link | Pass | Pass | Home opens Privacy & security (`ms-settings:privacy`); Pro opens BitLocker Control Panel. Raw `deviceencryption` URI fell back to Settings Home on ineligible VMs | 2026-09-18 |
| Catalog 22/22 ↔ `$Modules` | Pass | Pass | Alias filter OK | 2026-09-16 |

## Module matrix (22/22)

Baseline Home before Harden: `ok=5 warn=2 fail=15`  
After Home soft + strict Harden (snapshot first), latest audit: `ok=17 warn=3 fail=2`

Post-Harden Home residuals:
- **FAIL (2):** SecureBoot (firmware off), DiskEncryption (Device Encryption not protecting)
- **WARN (3):** WindowsUpdate (Automatic but stopped), CredentialGuard (N/A on Home), OnlineAccounts (Microsoft account present)

| Module | Mode | Home | Pro | Proof / notes | Date |
|--------|------|------|-----|---------------|------|
| UAC | Auto | Pass | Pass (already OK) | Harden `changed:true` then Audit OK | 2026-09-16 |
| Firewall | Auto | Pass | Pass | Harden + re-audit OK (Pro: Public inbound Block) | 2026-09-16 |
| ASLR | Auto | Pass | Pass | Already OK at baseline | 2026-09-16 |
| SEHOP | Auto | Pass | Pass | Already OK at baseline | 2026-09-16 |
| DefenderHealth | Auto | Pass | Pass | Already OK at baseline | 2026-09-16 |
| WindowsUpdate | Auto | Pass | Pass | StartType Manual → Automatic | 2026-09-16 |
| MemoryIntegrity | Auto | Pass | AuditOnly FAIL | Home Apply OK. Pro: not hardened (personal) | 2026-09-16 |
| CredentialGuard | Manual | N/A WARN | AuditOnly FAIL | Home: not available. Pro: not configured; no Harden this wave. MS docs: Enterprise/Education | 2026-09-16 |
| WordMacros | Auto | Pass | Pass | Home Harden OK. Pro already OK | 2026-09-16 |
| ScreenTimeout | Auto | Pass | Pass | `powercfg` Apply; registry DC/AC 60s. **No longer check-only** | 2026-09-16 |
| LSAProtection | Auto | Pass | AuditOnly FAIL | Home Apply OK. Pro: not hardened this wave | 2026-09-16 |
| SecureBoot | Manual | Fail | Pass | Home: firmware off. Pro: enabled. Script check-only forever | 2026-09-16 |
| SMBv1 | Auto | Pass | Pass | Already disabled | 2026-09-16 |
| OnlineAccounts | Manual | Warn | Pass | Home: Microsoft account → WARN. Pro: local only OK. Check-only | 2026-09-16 |
| PasswordOnWake | Auto | Pass | Pass | Policy AC/DC enforced | 2026-09-16 |
| FileExtensions | Auto | Pass | Pass | HideFileExt cleared | 2026-09-16 |
| WindowsCopilot | Auto | Pass | Pass | Policy + button disabled | 2026-09-16 |
| OneDrive | Auto | Pass | Skip | Home: uninstall/disable OK. Pro: not hardened (personal) | 2026-09-16 |
| DiskEncryption | Manual | Fail | AuditOnly FAIL | Home: C: fully decrypted. Pro: C: fully encrypted, protection suspended, TPM protector. `-Harden` verified `changed:false` with no state change | 2026-09-17 |
| BlockUSB | Auto | Pass | Pass | Home Harden OK. Pro already blocked (no Harden this wave) | 2026-09-16 |
| SecureDNS | Auto | Pass | Pass | Already 9.9.9.9 (Home DNS prep) | 2026-09-16 |
| CFA | Auto | Pass | Skip | Home Harden OK. Pro: not hardened (personal) | 2026-09-16 |

## Restore Points (GUI + APIs)

| Capability | API / path | Home | Pro | Notes | Date |
|------------|------------|------|-----|-------|------|
| Detect protection off | DisableSR / protection query | Pass | Pending GUI retest | False “off” fixed (DisableSR only) | 2026-09-16 |
| Enable system protection | Scripted enable on system drive | Pass | Pending | | 2026-09-16 |
| Create restore point | `Checkpoint-Computer` + sequence verification | Pass | Pending | Point #6 created; global frequency override removed afterward | 2026-09-17 |
| List restore points | WMI / `Get-ComputerRestorePoint` | Pass | Pending | Auto-refresh on Restore tab show | 2026-09-16 |
| Restore + reboot confirm | WMI `SystemRestore.Restore` + explicit reboot | Pass E2E | Pending | Restored point #6; post-point HKLM marker removed; `GetLastRestoreStatus=1` | 2026-09-17 |
| Post-reboot outcome | WMI `GetLastRestoreStatus` + registry context | Pass | Pending | `RestoreStatusResult=0`, no EdgeCore context | 2026-09-17 |
| Fallback wizard | `rstrui.exe` | Pass (available) | Pending | Kept on purpose (product decision) | 2026-09-16 |

## GUI checklist (WinUI)

| Item | Home | Pro | Notes | Date |
|------|------|-----|-------|------|
| Launch elevated (UAC `requireAdministrator`) | Pass* | Pass | *See VMware 3D note | 2026-09-16 |
| Dashboard Run security check (no auto-audit on appear) | Pass | Pass | Explicit click only | 2026-09-16 |
| Score / findings after audit | Pass | Pass | | 2026-09-16 |
| Auto re-audit after real Apply | Pass (wired) | Pending | `MainWindow` listens to apply engine | 2026-09-16 |
| Recommended / Strict / Custom presets | Pass | Pass | Custom when selection diverges; check-only excluded from apply set | 2026-09-16 |
| CHECK ONLY tag (SecureBoot, OnlineAccounts, DiskEncryption) | Pass | Pass | DiskEncryption opens native Settings + localized Microsoft instructions | 2026-09-18 |
| Apply confirm + Strict gate | Pass | Pass | GUI passes `-Force` after confirm | 2026-09-16 |
| Humanized apply logs + log path | Pass | Pass | `%APPDATA%\Opsek Security\Logs` | 2026-09-17 |
| Dark / Light / System theme | Pass | Pass | | 2026-09-16 |
| Language chrome EN/FR/ES/PT/DE | Pass | Pending | Module Title/Summary stay EN (product choice) | 2026-09-16 |
| Score card height sync | Pass | Pending | | 2026-09-16 |
| CheckDot / disabled row visuals | Pass | Pass | Dark SuccessWash / no white rows | 2026-09-16 |
| Latest Home publish build + visual smoke | Pass | n/a | Final build launched in session 1; user approved layout | 2026-09-17 |
| Branding and product folder | Pass | Pending Pro | `Opsek Security` PE metadata, native title and `Desktop\Opsek Security` | 2026-09-17 |
| Top content alignment | Pass | Pending Pro | Removed the internal title and 44 px gap on all four pages | 2026-09-17 |
| Onboarding removed | Pass | Pending Pro | Removed from Windows and macOS app wiring | 2026-09-17 |

## Remaining gaps (product)

1. **DiskEncryption (edition split)**
   - **Windows 11 Pro / Home:** audit only. GUI opens native Settings and a localized Microsoft Support BitLocker overview link (same pattern as macOS FileVault docs).
   - The check reports the OS volume state, percentage, method and protector types without logging secret recovery material.
2. **SecureBoot:** Firmware only; Manual forever for Apply.
3. **OnlineAccounts:** WARN on MicrosoftAccount / Domain / Unknown. Prefer clearer copy; avoid treating Unknown as online without evidence.
4. **CredentialGuard:** Home WARN expected; Pro FAIL until Enterprise-class config / hardware. Do not fake Apply success on Pro/Home.
5. **GUI Pro visual retest** of restore tab + i18n + latest apply UX still pending (personal machine, soft only).
6. **Baseline backlog** (LLMNR, ASR Standard, SmartScreen, …): see `windows/SECURITY_PROPOSALS.md`. Not in script yet.

## GUI launch (Home VMware): 2026-09-16

Home VM (Win11 Home 25H2, GPU `VMware SVGA 3D`) can fail-fast in `Microsoft.UI.Input.dll` / `Microsoft.ui.xaml.dll` (`c0000602` / `c000027b`) when 3D accel is on.

Workaround: power off VM → VMware Display → disable **Accelerate 3D graphics** → power on → relaunch `Desktop\Opsek Security\OpsekHardening.exe`.

App skips Mica / custom title bar on detected VMs; that alone is not enough on SVGA 3D. Same unpackaged build runs on Pro (Intel Arc) without this workaround.

## Sign-off

| Gate | Status |
|------|--------|
| 22/22 module journal Home+Pro | Done (Pro destructive skipped by policy) |
| Script `-Force` / `changed` / DiskEncryption check | Done |
| Restore APIs in GUI | Home E2E pass, including reboot and rollback marker |
| SECURITY_PROPOSALS.md | Done (separate doc) |
| User Home visual GUI retest of latest build | Done |
| Push / merge to `develop` | After Home GUI OK |
