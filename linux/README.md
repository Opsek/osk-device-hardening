# Opsek Hardening for Linux

Bash scripts that harden Debian, Ubuntu, Fedora and RHEL-family systems
(CentOS, Alma, Rocky). They run as root.

## Before you start

- **SSH.** Both profiles turn off SSH password login and root login. Set up
  key-based login for a normal user first, or you will be locked out.
- **Strict moves SSH.** The Strict profile (`paranoid`) moves SSH to a random
  port between 20000 and 60000, stored in `/etc/ssh/paranoid_ssh_port`. The
  firewall allows that port and blocks port 22. Note the port before you
  disconnect.
- **Firewall rules are replaced.** On Debian and Ubuntu, UFW is reset, so any
  rules you added are deleted.
- **Routing stops.** IP forwarding is turned off, which breaks Docker
  networking, VPN servers and routers.
- **Preview first** with `--dry-run`.
- **Take a backup or a VM snapshot.** The scripts keep a copy of most
  configuration files they change, but package upgrades, firewall rules and
  service states are not saved, and there is no one-step undo.

## Install and run

```bash
git clone https://github.com/Opsek/opsek-hardening.git
cd opsek-hardening/linux
sudo ./install.sh
sudo /opt/opsek/linux/main.sh --profile recommended --dry-run
sudo /opt/opsek/linux/main.sh --profile recommended
```

`install.sh` copies the scripts to `/opt/opsek/linux`, owned by root. Run
them from there. `main.sh` refuses to run as root from a folder your user
account can change, such as the clone, because any program running as you
could then slip code into a root run. Run `sudo ./install.sh` again after you
update the clone.

| Option | What it does |
|---|---|
| `--profile recommended` | The default profile |
| `--profile paranoid` | The Strict profile |
| `--dry-run` | Shows what would change, changes nothing |
| `-y`, `--yes` | Skips the main confirmation. An upgrade that would remove packages, and opening ports for web servers, still ask |
| `-v`, `--verbose` | Shows more detail |

## What the profiles change

| Area | Recommended | Strict adds |
|---|---|---|
| Updates | Debian and Ubuntu: installs updates, asks before an upgrade that would remove or replace packages, and turns off `popularity-contest`. Fedora and RHEL: installs all updates without asking | |
| SSH | No password or root login, 3 login attempts, unresponsive connections dropped after 10 minutes, no forwarding. The new settings are checked with `sshd -t` before SSH reloads | Random SSH port |
| Firewall | Blocks incoming connections except SSH. UFW (Debian, Ubuntu) also asks whether to open ports for web servers it finds. firewalld (Fedora, RHEL) uses the public zone | UFW only: blocks port 22, rate-limits SSH, logs more |
| Accounts | Locks system accounts. New accounts: passwords expire after 90 days, with at least 7 days between changes and a warning 14 days before. Existing accounts keep their password expiry settings | New accounts: passwords expire after 30 days, with at least 21 days between changes |
| `sudo` | Logs to `/var/log/sudo.log`, needs a terminal, 3 password tries | |
| Services | Turns off telnet, FTP, xinetd and TFTP | Also turns off Avahi and CUPS (local discovery and printing) |
| Kernel and network | Safer `sysctl` network and kernel settings. Turns off IP forwarding. Turns off the kernel's handling of IPv6 router advertisements (`accept_ra`): where the kernel handles them, as with ifupdown, IPv6 addresses and routes from them stop working. NetworkManager and systemd-networkd handle router advertisements themselves and are not affected. Blocks rarely used file systems and network protocols | Turns off IPv6 |
| File systems | `/tmp` and `/var/tmp` mounted `nodev,nosuid,noexec`, when they have their own line in `/etc/fstab` | |
| Permissions | `/etc/shadow` and `/etc/gshadow`: `root:shadow 0640` where a `shadow` group exists (Debian, Ubuntu), `root:root 0000` otherwise (Fedora, RHEL). A stricter mode is kept. Tightens permissions on `/etc/passwd`, `/etc/group`, `sudo` and system files | Restricts `/boot`, kernel modules and cron folders to root |
| Scheduled tasks | Only root can use `cron` and `at`, until you add users to `/etc/cron.allow` and `/etc/at.allow` | |
| Logging | Keeps system logs on disk (rsyslog or journald) | Fail2ban bans an IP address for 48 hours after 2 failed SSH logins within 5 minutes |
| Login banner | Replaces `/etc/issue`, `/etc/issue.net` and `/etc/motd` with a short warning | |

## Files

| What | Where |
|---|---|
| Installed scripts | `/opt/opsek/linux` |
| Log | `/var/log/linux-harden.log` |
| Copies of changed files | `/var/backups/linux-harden/` |

## Do these by hand

- **Disk encryption** (LUKS) when you install the system.
- **Firmware password** and Secure Boot in the BIOS or UEFI settings.
- **Hardening of your own services**, such as web servers and databases.
