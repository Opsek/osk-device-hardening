# Linux reference

This page lists the options of the Linux scripts, what each profile changes,
and the files that a run writes. For the steps, see the
[Linux guide](README.md).

## Options

Run `main.sh` from `/opt/opsek/linux` with `sudo`.

| Option | Effect |
|---|---|
| `--profile recommended` | Uses the Recommended profile. This is the default |
| `--profile paranoid` | Uses the Strict profile. Give the name as a separate argument, not as `--profile=paranoid` |
| `--dry-run` | Lists the steps of the profile. Changes no system setting |
| `-y`, `--yes` | Skips the first question. The questions of the update and firewall steps still appear |
| `-v`, `--verbose` | Shows more detail, such as each setting and each backup |
| `-h`, `--help` | Shows the options |

`install.sh` takes no options. It needs `sudo`.

## Exit codes

| Code | Meaning |
|---|---|
| `0` | The run is complete. A run that you cancel, `--help` and an unknown option also exit with `0` |
| Other | A step failed. The run stopped there, and the later steps didn't run |

## Distributions

| `ID` in `/etc/os-release` | Family | Updates | Firewall |
|---|---|---|---|
| `debian`, `ubuntu`, `raspbian` | Debian | `apt-get` | UFW |
| `fedora` | Fedora | `dnf` | firewalld |
| `rhel`, `centos`, `almalinux`, `rocky` | RHEL | `dnf`, or `yum` if `dnf` is missing | firewalld |
| Any other `ID` | Unknown | Skipped | Skipped |

The scripts don't check the version of the distribution.

## What the profiles change

The Strict profile is called `paranoid` in the scripts.

| Area | Recommended | Strict adds |
|---|---|---|
| Updates | Debian family: updates the package lists, and installs the updates. Asks before a full upgrade when it differs from a safe upgrade. After a full upgrade, runs `apt-get autoremove`. Removes `popularity-contest`, and holds it. Fedora and RHEL families: installs all updates without a question | Nothing |
| SSH | Applies when an SSH server is installed. Turns off root login. Turns off password login when an account other than root has a key in one of its `AuthorizedKeysFile` files, or when `AuthorizedKeysCommand` or `TrustedUserCAKeys` is set. Otherwise, leaves password login as it is, and logs a warning. Allows 3 authentication attempts for each connection, 5 sessions, and 30 seconds to log in. Drops a connection that doesn't answer for 10 minutes. No X11, TCP or agent forwarding. Checks the new settings with `sshd -t` before it reloads SSH | A random SSH port between 20000 and 60000. With SELinux on, the port gets the `ssh_port_t` label |
| Firewall, UFW | Resets UFW. Blocks incoming connections, and allows outgoing ones. Allows the SSH ports when SSH runs or starts at boot. Asks before it opens a port for a running Apache or nginx server. Sets low logging | Blocks port 22, unless SSH also listens on it. Limits the rate of connections to the SSH port. Sets high logging |
| Firewall, firewalld | Sets the default zone to `public`. Opens the SSH ports when SSH runs or starts at boot. Keeps the services that the zone already allows | Opens the new SSH port |
| Accounts | Sets the login shell to `/usr/sbin/nologin` for each system account that has a login shell. A system account has a UID from 1 to `UID_MIN` minus 1 in `/etc/login.defs`, or to `SYS_UID_MAX` when that is lower, and 999 at most. An account keeps its shell, with a warning in the log, when it started the run with `sudo`, is in the `sudo`, `wheel`, or `admin` group, has a password, or has a key in one of its `AuthorizedKeysFile` files. Saves the old shells in `login-shells`. Passwords don't change. In `/etc/login.defs`, new passwords expire after 90 days, with at least 7 days between changes and a warning 14 days before. Sets `UMASK 027`. Existing accounts keep their password expiry | New passwords expire after 30 days, with at least 21 days between changes |
| `sudo` | Logs to `/var/log/sudo.log`. Needs a terminal (`requiretty`, `use_pty`). Allows 3 password attempts. Installs `sudo` if it is missing | Nothing |
| Services | Turns off the `telnet`, `vsftpd`, `xinetd` and `tftp` services. Turns on time synchronization | Also turns off `avahi-daemon` and `cups` (local discovery and printing) |
| Kernel and network | Turns off IPv4 forwarding, ICMP redirects and source routing. Ignores ICMP broadcasts and bogus error responses. Turns on SYN cookies. Turns off IPv6 redirects and router advertisements (`accept_ra`). Sets `randomize_va_space` to `2`, `kptr_restrict` to `2` and `dmesg_restrict` to `1` | Turns off IPv6 |
| Kernel modules | Blocks the loading of the `cramfs`, `freevxfs`, `jffs2`, `hfs`, `hfsplus` and `udf` file systems, and of the `dccp`, `sctp`, `rds` and `tipc` protocols. Modules that are loaded stay loaded until a restart | Nothing |
| `/tmp` and `/var/tmp` | When one has its own line in `/etc/fstab`, adds `nodev`, `nosuid` and `noexec` to the options of that line, and removes `dev`, `suid` and `exec`. Then remounts the folder with these options. Logs a warning for each of `/home`, `/var`, `/tmp` and `/var/tmp` that has no line of its own | Nothing |
| Permissions | `/etc/shadow` and `/etc/gshadow`: `root:shadow 0640` where a `shadow` group exists (Debian, Ubuntu), `root:root 0000` otherwise. A stricter mode stays. `/etc/passwd` and `/etc/group`: `root:root 0644`. `/etc/sudoers`: `0440`. `/root`: `0700`. `/var/log`: `root:root 0755` | `/boot`, `/lib/modules`, `/var/crash` and the cron folders in `/etc`: `root:root 0700`. `/usr/local/bin` and `/usr/local/sbin`: `root:root 0755`. A missing folder is skipped |
| Scheduled tasks | Deletes `/etc/cron.deny` and `/etc/at.deny`. Creates empty `/etc/cron.allow` and `/etc/at.allow` files if they are missing, and sets them to mode `0600`. Only root can then use `cron` and `at`, until you add users to these files | Nothing |
| Logging | Keeps system logs on disk: turns on `rsyslog` if it is installed, or sets `Storage=persistent` for journald | Fail2ban bans an IP address for 48 hours after 2 failed SSH logins within 5 minutes. It watches every SSH port |
| Login banner | Replaces `/etc/issue`, `/etc/issue.net` and `/etc/motd` with `Authorized access only. Activity is monitored.` | Nothing |

## Files

| What | Where |
|---|---|
| Installed scripts | `/opt/opsek/linux` |
| Log | `/var/log/linux-harden.log`. Each run adds to it, a dry run included |
| Copies of changed files | `/var/backups/linux-harden/<YYYYMMDD-HHMMSS>/`, one folder for each run, with the original paths inside |
| Original login shells | `login-shells` in the folder of the run, with one `<name>:<shell>` line for each account that the run changed |
| Strict SSH port | `/etc/ssh/paranoid_ssh_port` |

A run creates these files, and keeps no copy of them. To undo their changes,
delete them:

- `/etc/sysctl.d/99-harden.conf`. The values stay active until a restart.
- `/etc/modprobe.d/harden.conf`
- `/etc/sudoers.d/99-hardening`
- `/etc/cron.allow` and `/etc/at.allow`
- `/etc/fail2ban/jail.local`, in Strict
- `/etc/ssh/paranoid_ssh_port`, in Strict

A run doesn't save package upgrades, firewall rules, or service states.
