# 🛡️ macOS Hardening Script

This project provides a comprehensive security hardening solution for macOS systems, integrating both CIS (Center for Internet Security) benchmarks and OPSEK-specific security measures. It is designed to enhance the security posture of macOS machines through automated configuration and hardening processes. 

> **Requires Administrator privileges** for full effect.

---

## ⚠️ Important Warnings

Before running the script:

1. **Backup your system** — some actions may be difficult to revert
2. **Test first using** `--dry-run` to preview changes
3. **Expect behavior changes** — strict security measures may impact applications
4. **Requires root access** — run with `sudo`
5. **Manual configuration may still be required** for certain protections (e.g. FileVault, full Lockdown Mode)
6. **Application compatibility** is not guaranteed under highly restricted profiles

---

## Installation

```bash
git clone <repository-url>
cd macos-hardening
chmod +x main.sh
```

Review `config/settings.conf` before execution to adjust default policy settings.

---

## 🚀 Hardening Configuration (Traditional Approach)


### 🚀 Usage

The script provides different security profiles depending on your security needs:

```bash
# Default recommended profile
sudo ./main.sh

# Test mode (no changes applied)
sudo ./main.sh --dry-run

# Apply hardening, then run the CIS/OPSEK compliance checks
sudo ./main.sh --checks

# Run the compliance checks only, applying nothing (read-only audit)
sudo ./main.sh --checks-only

# Maximum restrictions (may affect usability)
sudo ./main.sh --paranoid

# Enable Lockdown-compatible restrictions (macOS 13+)
sudo ./main.sh --lockdown
```

![Demo](assets/macos_howto.gif)


### Available Hardening Profiles

| Profile         | Type       | Description                                                 |
| --------------- | ---------- | ----------------------------------------------------------- |
| **recommended** | Traditional| Balanced security for most users                            |
| **paranoid**    | Traditional| Maximum hardening for high-risk environments                |
| **lockdown**    | Traditional| Activates Lockdown Mode compatible restrictions (macOS 13+) |


---

### 🔧 Hardening Capabilities (Traditional)

#### 🖥️ System Security

| Command                    | What we do                         | What it protects                               |
| -------------------------- | ---------------------------------- | ---------------------------------------------- |
| `update_system`            | Keep system and packages updated   | Prevents exploitation of known vulnerabilities |
| `enable_gatekeeper`        | Enforce app signing/notarization   | Blocks malicious or unauthorized apps          |
| `configure_hibernate_mode` | Secure sleep/hibernation states    | Stops data exposure from RAM or sleep image    |
| `harden_kernel`            | Apply kernel security parameters   | Hardens against kernel exploitation            |
| `fix_system_permissions`   | Repair system file permissions     | Prevents privilege escalation                  |
| `fix_library_permissions`  | Secure user & system library paths | Stops code injection & abuse                   |

---

#### 🌐 Network Security

| Command                       | What we do                           | What it protects                   |
| ----------------------------- | ------------------------------------ | ---------------------------------- |
| `enable_firewall`             | Enable & enforce macOS firewall      | Blocks unauthorized network access |
| `disable_internet_sharing`    | Disable hotspot and sharing features | Prevents rogue access              |
| `disable_remote_apple_events` | Block remote AppleScript control     | Avoids remote code execution       |
| `disable_bonjour`             | Disable mDNS where not required      | Reduces network exposure radius    |
| `disable_wake_on_lan`         | Disable remote wake                  | Stops remote manipulation          |
| `disable_ipv6_on_interfaces`  | Disable IPv6 on unused interfaces    | Mitigates IPv6-based attacks       |

---

#### 🔐 Access Control

| Command                      | What we do                       | What it protects                          |
| ---------------------------- | -------------------------------- | ----------------------------------------- |
| `disable_automatic_login`    | Require login on boot            | Prevents local unauthorized access        |
| `require_password_wake`      | Password required after sleep    | Protects against physical access          |
| `configure_password_policy`  | Enforce strong password rules    | Stops weak password compromise            |
| `disable_guest_account`      | Disable guest login              | Prevents anonymous access                 |
| `disable_root_account`       | Lock root user                   | Prevents root login abuse                 |
| `configure_sudo_timeout`     | Reduce sudo session lifetime     | Limits privilege escalation               |
| `require_admin_system_prefs` | Admin needed for system settings | Prevents unauthorized system modification |

---

#### 🧭 Privacy & Data Protection

> ⚠️ **FileVault must be enabled manually** (System Settings → Privacy & Security → FileVault)

| Command                         | What we do                    | What it protects                 |
| ------------------------------- | ----------------------------- | -------------------------------- |
| `secure_home_folders`           | Secure access permissions     | Prevent cross-user data exposure |
| `configure_privacy_settings`    | Harden privacy preferences    | Minimize tracking & data leakage |
| `disable_location_services`     | Restrict geolocation services | Block location-based tracking    |
| `disable_spotlight_suggestions` | Disable online Suggestions    | Stop data sent externally        |
| `disable_diagnostics`           | Disable analytics upload      | Prevent telemetry exfiltration   |

---

#### 🧩 Lockdown Mode Protection (macOS 13+)

Specialized configuration for environments facing highly targeted attacks.

| Command                | What we do                                  | What it protects                                    |
| ---------------------- | ------------------------------------------- | --------------------------------------------------- |
| `enable_lockdown_mode` | Apply Lockdown Mode compatible restrictions | Reduces zero-click and spyware exploitation surface |

This includes:

✔ Harden Safari & WebKit
✔ Disable JIT & advanced web rendering (WebGL, plugins)
✔ Block external/remote content loading
✔ FaceTime protections
✔ Messages safety enhancements
✔ OS-level Lockdown preference flags

> ⚠️ When using `--lockdown`, **complete Lockdown Mode still must be manually activated**:
> **System Settings → Privacy & Security → Lockdown Mode → Turn On…**

---


## MDM Hardening Profile Generation (Recommended for macOS 26+)

**As of macOS 26, MDM profiles are the recommended approach for hardening.** Apple maintains these policies through system upgrades, making them more sustainable than direct configuration changes.

### 🚀 Usage

Generate MDM profiles that can be installed through **System Settings > General > Device Management**:

```bash
# Generate recommended MDM profile
./main.sh --generate-mdm

# Generate specific MDM profile (recommended, paranoid)
./main.sh --generate-mdm --mdm-profile paranoid
```

**Installation:**
1. Run the MDM generation command above
2. Open the generated `.mobileconfig` file (macOS will open System Settings)
3. Navigate to **Settings > General > Device Management**
4. Review and click **Install**
5. Authenticate with your password

**Benefits of MDM Approach:**
- ✅ Apple-supported and maintained policies
- ✅ Persists through system upgrades
- ✅ Easy to modify or remove via System Settings
- ✅ No need for root/sudo privileges
- ✅ Recommended by Apple for organizational hardening


![Demo MDM](assets/macos_mdm.gif)


While not all configurations implemented by the current iteration of hardening scripts can be covered by MDM profiles, this can help provide a baseline security posture that most critically is supported by Apple, will be maintained through system upgrades and is trivial to later perform policy changes.



### 🔧 Hardening Capabilities (MDM)

#### Recommended Profile

| Policy                   | What we do                              | What it protects                      |
| ------------------------ | --------------------------------------- | ------------------------------------- |
| **Password Policy**      | Min 12 chars, 1 complex, 5 fail lockout | Weak credential attacks               |
| **Screen Lock**          | Lock screen after 600 seconds (10 min)  | Unauthorized physical access          |
| **FileVault**            | Enforce disk encryption                 | Prevents data theft from lost drives  |
| **Firewall**             | Enable with stealth mode off            | Blocks unauthorized network access    |
| **Gatekeeper**           | Strict app validation required          | Blocks malicious unsigned apps        |
| **Auto Updates**         | Enable critical & security updates      | Closes known vulnerabilities          |
| **Login Window**         | Disable guest account & FDE auto-login  | Prevents anonymous access             |
| **SSH**                  | Disable remote SSH access               | Prevents remote code execution        |

#### Paranoid Profile

All **Recommended** policies **plus:**

| Policy                        | What we do                              | What it protects                                   |
| ----------------------------- | --------------------------------------- | -------------------------------------------------- |
| **Password Policy**           | Min 16 chars, 2 complex, 3 fail lockout | Extremely strong credential enforcement            |
| **Screen Lock**               | Lock screen after 60 seconds (1 min)    | Immediate protection against physical access      |
| **Firewall**                  | Enable with stealth mode ON             | Hides system from network reconnaissance           |
| **Auto-Login Disable**        | Prevent any automatic login             | Forces password authentication on every boot       |
| **Core Restrictions**         | Disable AirDrop, Bluetooth mods, Siri   | Blocks lateral movement & unauthorized features   |
| **Remote Access Block**       | Disable screen sharing & remote events  | Prevents remote control & AppleScript abuse        |
| **Safari Hardening**          | Disable autofill, unsafe downloads      | Protects against credential theft & drive-by exec |
| **DNS over HTTPS (DoH)**      | Force Cloudflare DoH protection         | Prevents DNS hijacking & ISP-level tracking        |
| **Sharing Restrictions**      | Disable AirDrop, content caching, media | Blocks exfiltration vectors                       |

---

## Audit / Checks Coverage

`--checks` (after hardening) and `--checks-only` (read-only audit, used by the GUI)
run the CIS and OPSEK compliance checks. The audit now flags, in addition to the
original controls:

- Firewall stealth mode (firewall on/off and stealth are detected across macOS 13
  through current; the `socketfilterfw` output strings changed on macOS 15+ and the
  checks now match every variant). "Block all incoming" is detected when present but
  is no longer required by the recommended profile (it breaks AirDrop and sharing),
  so it is reported as informational unless the paranoid profile turned it on.
- Pending macOS / app software updates (from the cached update count)
- Lock screen: the password requirement is read from `sysadminctl -screenLock status`,
  the authoritative source on macOS 13+, instead of the inert `com.apple.screensaver`
  defaults keys that System Settings no longer uses.
- Administrator password required for system-wide settings
- Show all filename extensions
- Lockdown Mode (always evaluated, not only when `--lockdown` was requested)
- AirDrop, Handoff and the AirPlay receiver, graded from the live OS state
  (`com.apple.sharingd DiscoverableMode` for AirDrop, `useractivityd` for Handoff,
  `com.apple.controlcenter` for the AirPlay receiver), so toggling the real setting
  in System Settings is reflected on the next scan.

All compliance checks run on every audit. A failing CIS check no longer aborts the
run before the OPSEK checks (Bluetooth, Wi-Fi, Lockdown Mode, AirDrop, keyboard), so
those always appear. Failed critical controls (FileVault, firewall, Gatekeeper) are
reported as failures rather than warnings, so they weigh fully in the GUI security
score instead of being half-credited.

Per-user settings are read from and written to the logged-in user's account, not
root. Running the hardening under `sudo` previously wrote screen lock, Finder,
Safari, AirDrop and similar per-user preferences into root's domain, so they never
took effect for the actual user. They now apply to the login user.

## Known limitations (require manual action or a restart)

Some controls cannot be fully set from a script because Apple provides no supported
command-line interface:

- **FileVault** cannot be enabled non-interactively (it needs a login password and a
  recovery key). Turn it on in System Settings, Privacy & Security, FileVault. The
  audit flags it as a failure until it is on.
- **Lockdown Mode** has no command-line toggle. The script applies the related,
  compatible hardening; the real toggle must be turned on in System Settings,
  Privacy & Security, Lockdown Mode, after which a restart is required. The audit
  flags it until enabled.
- **Advanced Data Protection** for iCloud is an account-side setting with no local
  API, so it cannot be enabled or reliably detected by the tool.
- **Screen lock password (CIS 5.9)** cannot be set non-interactively on macOS 13+:
  `sysadminctl -screenLock` requires the user's password and the old
  `com.apple.screensaver` defaults keys are inert. The script detects the current
  state and guides the user to set Require password to Immediately in System Settings,
  Lock Screen; the MDM profile can enforce it as a managed preference.
- Some controls (Lockdown Mode, kernel boot-args under SIP) only take effect after a
  **logout or restart**. The GUI remediation details note this.

### Snapshots and the GUI

Snapshots are written under `/var/backups/macos_hardening/backup_<timestamp>/`. That
tree ships as `700 root:wheel`, so the non-root GUI could not list it and the
Snapshots tab looked empty. The installer and every hardening Apply now relax the
parent to `711` (traverse-only) and the hardening root to `755` (listable), while each
`backup_<timestamp>/` directory stays `700` so snapshot contents remain root-only. A
small world-readable `backup_<timestamp>.meta` sidecar (restorable change count, size,
rollback name) lets the GUI show snapshot details without elevation. Existing installs
self-heal on the next Apply, or by re-running `sudo ./install.sh`.

**Restore reverts system toggles, not just files.** Hardening changes two kinds of
state: configuration files (backed up and restored from the snapshot) and live system
toggles such as the firewall, Gatekeeper, Remote Apple Events, sharing services, network
time, power settings, and (in Paranoid) Wi-Fi, IPv6 and Bluetooth. Every Apply now also
writes a `revert_state.sh` journal that records each toggle's pre-Apply value before it
is changed. The generated `rollback_hardening_<timestamp>.sh` restores the files,
re-applies the firewall from the snapshot, then replays the journal, and finishes with a
summary line `OPSEK_ROLLBACK_OK` (the GUI uses that sentinel to confirm a real restore
rather than reporting a silent success). The Snapshots tab count is the number of
restorable changes (config files plus captured reverts). A few steps are intentionally
not reverted because undoing them would weaken the Mac or cannot be undone safely: the
root account stays disabled, tightened file permissions stay in place, and a removed
Guest home is not recreated. Some changes take full effect only after a restart.

## Repository Structure

```
macos-hardening/
├── README.md
├── main.sh
├── config/
│   ├── profiles.conf
│   └── settings.conf
├── modules/
│   ├── cis/
│   │   ├── system.sh
│   │   ├── network.sh
│   │   ├── services.sh
│   │   ├── permissions.sh
│   │   └── users.sh
│   ├── internals/
│   │   ├── bluetooth.sh
│   │   ├── wifi.sh
│   │   ├── lockdown.sh
│   │   ├── privacy.sh
│   │   └── kernel.sh
│   └── mdm/
│       ├── profile_generator.sh
│       ├── policies.sh
│       └── README.md
├── utils/
│   ├── common.sh
│   ├── logging.sh
│   └── backup.sh
└── checks/
    ├── cis_checks.sh
    └── opsek_checks.sh
```

---

## Support

Found a bug? Have a request?
Please open an issue in the project repository.

