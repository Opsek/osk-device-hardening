# macOS reference

This page lists the options of the macOS scripts and what each profile
changes. It also lists what a restore leaves in place, and the files that
Opsek Hardening writes. For the steps, see the [macOS guide](README.md).

## Command-line options

Run `main.sh` from `/Library/Opsek/macos`. Every option except the MDM options
needs `sudo`.

| Option | Effect |
|---|---|
| (none) | Applies the Recommended profile, after the question `Continue with hardening? (y/N)` |
| `--paranoid` | Uses the Strict profile instead of the Recommended profile |
| `--dry-run` | Shows what the profile would change. Changes nothing, and saves no restore point |
| `--checks-only` | Runs the checks only. Changes no security setting |
| `--checks` | Applies the profile, then runs the checks. Then asks `Restart now? (y/N)` |
| `--snapshot-only` | Saves a restore point, and changes nothing |
| `--yes` | Answers Yes to every question of the script, the restart question included |
| `--verbose` | Shows each command, and writes it to the log |
| `--generate-mdm` | Generates an MDM configuration profile in the `mdm_profiles` folder next to `main.sh`. Needs no `sudo` |
| `--mdm-profile <name>` | With `--generate-mdm`, selects `recommended` (the default) or `paranoid` |
| `--mdm-stdout` | With `--generate-mdm`, prints the profile instead of writing a file |
| `--help`, `-h` | Shows the options |

`--paranoid` doesn't change the MDM profile. Use `--mdm-profile paranoid` for
that. Without `--generate-mdm`, the `--mdm-profile` and `--mdm-stdout` options
have no effect, and the run applies the profile.

`install.sh` takes no options. It needs `sudo`.

## Exit codes

| Run | Exit code |
|---|---|
| An apply | `0`, also when some changes fail. Failed changes show as `✗ <function> failed`, and the run prints `OPSEK_APPLY_FAILED failures=<count>` |
| `--checks-only` | The number of reported issues. Unavailable checks reported as information do not count as failures |
| `--snapshot-only`, `--generate-mdm`, or a cancelled apply | `0` |
| An error, such as a missing `sudo` or an unknown option | `1` |

## What the profiles change

The app calls the second profile Strict. The scripts call it `paranoid`.

### Recommended

| Area | What changes |
|---|---|
| Updates | Checks for macOS updates, and downloads them. Installs security responses and system data files. Turns on automatic updates for App Store apps |
| Sharing | Turns off Remote Apple Events, Internet Sharing and Printer Sharing. Printing to your own printers keeps working. Turns off guest access to shared folders over AFP and SMB, and Bonjour advertising |
| Firewall | Turns on the firewall, stealth mode and firewall logging. Signed apps don't get incoming connections automatically |
| Apps | Turns Gatekeeper on. Shows all file extensions in Finder |
| Safari | Doesn't open downloaded files automatically. Blocks pop-ups and Java. Warns about fraudulent sites, and sends Do Not Track. Sets the policies for location requests and stored website data |
| Login and lock | Starts the screen saver after 20 minutes. Turns off automatic login, the guest account and password hints. Shows this message in the login window: "This system is for authorized users only. All activity is logged and monitored." |
| Passwords | A new password needs at least 14 characters, with letters and numbers. The rule applies the next time a password changes |
| Keychain | Locks the login keychain when the Mac sleeps, and sets a timeout of 6 hours |
| Disk and memory | Checks that FileVault is on, and warns if it is off. Sets standby after 2 hours, and `hibernatemode 25`, which writes memory to disk and powers the memory off |
| Privacy | Turns off Siri, dictation and the automatic sending of diagnostics to Apple |
| Accounts and files | Sets the login shell of the root account to `/usr/bin/false`. Makes each home folder in `/Users` private to its owner, except `Shared` |
| Logging and time | Turns on security auditing. Turns on network time with `time.apple.com` |
| Certificates | Requires certificate revocation checks (OCSP and CRL) when a certificate gives a revocation address |

The per-user settings go to the account that ran `sudo`. The app applies them
to the account that is logged in.

### Strict adds

| Area | What changes |
|---|---|
| Remote access | Turns off Screen Sharing, File Sharing, Remote Management, Remote Login (SSH), Wake for network access, and the HTTP and NFS servers |
| Firewall | Blocks all incoming connections. AirDrop and sharing stop working |
| Wireless | Turns off Wi-Fi, stops users from turning it on, and hides its menu bar icon. Turns off Bluetooth and AirDrop |
| Login | The login window asks for a name and a password. Turns off fast user switching. System-wide settings need an administrator password. `sudo` asks for the password every time |
| Files | Removes write access for other users from `/Applications`, and from the files in `/usr/local` and `/Library`. Deletes `/Users/Guest` |
| Privacy | Turns off Location Services, Spotlight suggestions, Handoff, the AirPlay receiver, personalized ads and data sharing with third parties |
| Background services | Turns off `netbiosd`, `dhcp6d`, `alf.useragent` and `AppleShareClientCore` |
| Network | Turns off IPv6 on each network service |
| Keyboard | Turns off auto-correct, automatic capitals, smart quotes and dashes, period shortcuts, and press-and-hold. Sets a faster key repeat. Turns on full keyboard access |
| Logging | Replaces `/etc/security/audit_control`. Keeps audit logs for 60 days or 10 GB. Logs package installs |
| Memory and boot | Removes the FileVault key from memory on standby, so the Mac asks for the password when it wakes from standby. Adds `-v` (verbose boot) to the boot arguments, and only warns if it can't |

## What a restore doesn't undo

A restore copies back the saved files and turns services and switches back to
their saved state. These changes stay:

- The login shell of the root account stays `/usr/bin/false`.
- The tightened permissions of home folders, `/Applications`, `/usr/local` and
  `/Library` stay.
- A deleted `/Users/Guest` folder is not created again.
- The guest account stays off at the account level.
- The keychain lock settings stay.
- Network time and its server stay on.
- Automatic updates for App Store apps stay on.
- The firewall settings for signed apps and for logging stay.
- A settings file that didn't exist before the apply stays.

A point from **Create a point** or `--snapshot-only` saves no settings files.
It records services, switches, power settings, the boot arguments, the
firewall state and the password policies.

## MDM profile contents

| Setting | Recommended | Strict |
|---|---|---|
| Password | At least 14 characters and 1 symbol. Expires after 90 days. The account locks after 5 failed attempts | At least 16 characters and 2 symbols. Expires after 90 days. The account locks after 3 failed attempts |
| Screen saver | Starts after 10 minutes, and asks for the password at once | Starts after 1 minute, and asks for the password at once |
| FileVault | Users can't turn FileVault off. The profile doesn't turn it on | Same |
| Firewall | On, with stealth mode on | Same |
| Gatekeeper | Apps from the App Store and identified developers | Same |
| Software updates | Checks, downloads and installs updates, macOS updates included | Same |
| Login window | No guest account. No automatic login after FileVault unlocks | Also no automatic login |
| Restrictions | None | Turns off AirDrop, Siri, dictation, Handoff, iCloud Drive, iCloud Keychain and iCloud Photos. Turns off content caching and media sharing. Turns off diagnostic submission and Spotlight internet results. Users can't change Bluetooth settings. Turns off Screen Sharing and Remote Apple Events |
| Safari | None | Turns off AutoFill for passwords and credit cards |
| DNS | None | DNS over HTTPS with Cloudflare |

A custom profile keeps the values of the preset you started with. For example,
adding DNS over HTTPS to Recommended keeps its 14-character minimum and
10-minute screen lock. Choosing Strict first keeps the stricter password and
lock settings even when you remove individual restrictions.

Recommended has seven payloads. Strict has fifteen payloads across thirteen
rows. In Strict, the login row includes a second payload that disables
automatic login. The sharing row always groups two payloads. The app asks for
confirmation before generating a profile that includes this group.

The profile contains only these payload types:

- `com.apple.mobiledevice.passwordpolicy`
- `com.apple.screensaver`
- `com.apple.MCX`
- `com.apple.security.firewall`
- `com.apple.systempolicy.control`
- `com.apple.SoftwareUpdate`
- `com.apple.loginwindow`
- `com.apple.applicationaccess`, in Strict only
- `com.apple.Safari`, in Strict only
- `com.apple.dnsSettings.managed`, in Strict only

The profile is not signed, and it is marked as not removable by the user. You
remove it in **System Settings** with an administrator password.

## Security score

The app computes the score from the checks of the last scan. Each check counts
by its importance: 3 for **Critical**, 2 for **High**, and 1 for **Medium** and
**Low**. A pass counts in full, a warning counts as half, and a failure counts
as zero. Informational rows do not contribute to the score. The default scan
treats Wi-Fi as optional. A lock screen delay of up to 5 seconds passes. The
app keeps the score until it quits.

## Files

| What | Where |
|---|---|
| Installed scripts | `/Library/Opsek/macos` |
| Restore points | `/var/backups/macos_hardening/backup_<time>/`, with a `backup_<time>.meta` file next to each folder |
| Rollback script | `rollback_hardening_<time>.sh` in the folder of the restore point |
| Script logs | `/var/log/macos_hardening_<time>.log` |
| MDM profiles made by the app | `~/Library/Application Support/Opsek Hardening/mdm_profiles/` |
| MDM profiles made by the scripts | `mdm_profiles/` next to `main.sh` |
| `sudo` timeout of Strict | `/etc/sudoers.d/timeout` |

`<time>` has the form `YYYYMMDD_HHMMSS`. Every run except MDM generation writes
a log, `--dry-run` included.

The scripts delete restore points that are older than `BACKUP_RETENTION_DAYS`
after each apply and each `--snapshot-only` run. The default is 30 days. To
change it, edit `config/settings.conf` in the clone, and run
`sudo ./install.sh` again. The app deletes restore points that are older than
30 days, whatever this value is.
