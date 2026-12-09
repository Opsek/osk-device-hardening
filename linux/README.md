# Opsek Hardening for Linux

Opsek Hardening for Linux is a set of Bash scripts that harden a Linux system
as root. They support Debian, Ubuntu, Raspberry Pi OS, Fedora, RHEL, CentOS,
AlmaLinux and Rocky Linux. The scripts read the `ID` in `/etc/os-release`. On
another distribution, they run, but they skip the updates and the firewall.

The scripts have no scan. `--dry-run` lists the steps of a profile instead.
The [Linux reference](reference.md) lists what each profile changes.

## Before you start

Read these warnings before you apply a profile:

- SSH keys. When an SSH server is installed, both profiles turn off SSH
  login as root. They turn off SSH login with a password only when an
  account other than root has a key in `~/.ssh/authorized_keys`. Otherwise,
  password login stays as it is, and the run logs a warning. The scripts
  don't check that the key works. Set up key login for a normal user first,
  and test it.
- SSH port in Strict. The Strict profile (`paranoid`) moves SSH to a
  random port between 20000 and 60000. The port is in
  `/etc/ssh/paranoid_ssh_port`. With UFW, the firewall allows that port and
  blocks port 22. With firewalld, the firewall opens the new port, and port 22
  stays open if the zone allows the `ssh` service.
- Firewall rules. On Debian and Ubuntu, both profiles reset UFW, so the
  rules that you added are deleted.
- Routing. Both profiles turn off IPv4 forwarding. Without it, Docker
  networking, VPN servers and routers on the system stop working.
- IPv6. The Recommended profile turns off the kernel's handling of IPv6
  router advertisements (`accept_ra`). Where the kernel handles them, as with
  ifupdown, the IPv6 addresses and routes from them stop working.
  NetworkManager and systemd-networkd handle router advertisements
  themselves, so they are not affected. The Strict profile turns IPv6 off.
- Separate `/tmp`. When `/tmp` or `/var/tmp` has its own line in
  `/etc/fstab`, the run mounts it with `noexec`. Programs can't run files
  from that folder any more. Installers and build tools that run files from
  `/tmp` then fail.
- Packages. The run installs all available updates. It can also install
  the packages that it needs, such as `ufw`, `firewalld`, `sudo` and
  `fail2ban`.
- Undo. The scripts keep a copy of most configuration files that they
  change, but they have no one-step undo. Take a backup or a VM snapshot
  first.

## Install the scripts

```bash
git clone https://github.com/Opsek/osk-device-hardening.git
cd osk-device-hardening/linux
sudo ./install.sh
```

`install.sh` copies the scripts to `/opt/opsek/linux`, owned by root. Always
run them from there. As root, `main.sh` refuses to run from a folder that a
normal user can change, such as the clone. Otherwise, any program that runs as
that user could change the code that root runs.

To update the scripts, run `git pull` in the clone, then `sudo ./install.sh`
again. Each install replaces the whole copy.

## Preview a profile

```bash
sudo /opt/opsek/linux/main.sh --profile recommended --dry-run
```

For the Strict profile, use `--profile paranoid`. The preview asks for the
same confirmation as a real run. It changes no system setting. It writes the
log, and copies some configuration files to the backup folder.

## Apply a profile

1. Keep your current SSH session open until the end of these steps. If you
   can, open a console on the system too.
2. Run the profile.

   ```bash
   sudo /opt/opsek/linux/main.sh --profile recommended
   ```

3. When the script asks
   `Do you want to continue with the hardening process? (y/N)`, press `y`.
4. On Debian and Ubuntu, answer the other questions of the run. The update
   step can ask `Proceed with aggressive upgrade? [y/N]`. The firewall step
   asks before it opens a port for a web server that it finds.
5. For the Strict profile, note the SSH port.

   ```bash
   cat /etc/ssh/paranoid_ssh_port
   ```

6. From a new terminal, log in over SSH with your key, and with the new port
   in Strict.
7. If the login works, close the old session.
8. If the update step installed a new kernel, restart the system.

`-y` skips the first question only. Run the script in a terminal, because a
question without a terminal stops the run.

The script stops at the first step that fails, and the later steps don't run.
The log is in `/var/log/linux-harden.log`.

## Undo changes

The scripts have no one-step undo. Each run copies the files that it changes
to `/var/backups/linux-harden/<YYYYMMDD-HHMMSS>/`, under their original path.
The earliest folder of a real run holds the original files.

1. Find the copy of the file.

   ```bash
   sudo ls -R /var/backups/linux-harden
   ```

2. Copy it back. This example restores `sshd_config`.

   ```bash
   sudo cp -a /var/backups/linux-harden/<YYYYMMDD-HHMMSS>/etc/ssh/sshd_config /etc/ssh/sshd_config
   ```

3. Check the file and restart the service. For SSH, run `sudo sshd -t`, then
   restart `ssh` or `sshd` with `systemctl`.

To give an account its login shell back, find the account in the
`login-shells` file of the run. Then set the shell with `usermod`. Don't copy
`/etc/passwd` back, because the copy doesn't have the accounts that were
added after the run.

```bash
sudo cat /var/backups/linux-harden/<YYYYMMDD-HHMMSS>/login-shells
sudo usermod -s <shell> <name>
```

The run also creates files that have no copy. Delete them to undo their
changes. The [Linux reference](reference.md#files) lists them. Package
upgrades, firewall rules and service states are not saved.

A later run with the Recommended profile doesn't undo the Strict profile. For
example, IPv6 stays off, and Fail2ban keeps running.

## Change these settings yourself

- Disk encryption: turn on LUKS when you install the system.
- Firmware: set a firmware password, and turn on Secure Boot in the BIOS
  or UEFI settings.
- Your own services: harden the web servers, databases and other services
  that you run.

## Troubleshooting

| Problem | What to do |
|---|---|
| `ERROR: refusing to run as root from <folder>.` | Install the scripts with `sudo ./install.sh`, and run `/opt/opsek/linux/main.sh` |
| `This script must be run as root (sudo) to perform system hardening` | Run `main.sh` with `sudo` |
| `sshd_config cannot be applied, sshd was not reloaded or restarted` | The script put the previous `sshd_config` back, and stopped. Fix the error in the message, then run the script again |
| `Kept the login shell of <name> (UID <uid>), because ...` | The account has a UID in the system range, and a sign that someone logs in to it, such as a password or an SSH key. The run left its shell as it was. If nobody needs to log in to it, run `sudo usermod -s /usr/sbin/nologin <name>` |
| `No account other than root has an SSH key: PasswordAuthentication is left unchanged` | SSH password login is still on. Add a key to `~/.ssh/authorized_keys` of a normal user, test the key login, then run the script again |
| You can't log in over SSH after a run | Log in on the console. Restore `sshd_config` from the backup folder, check the port in `/etc/ssh/paranoid_ssh_port`, and allow it in the firewall |
| A program fails with `Permission denied` when it runs a file in `/tmp` | The run mounted `/tmp` with `noexec`. Remove `noexec` from the `/tmp` line in `/etc/fstab`, then run `sudo mount -o remount,exec /tmp` |
| `Failed to install EPEL repository` | On RHEL, CentOS, AlmaLinux and Rocky Linux, the Fail2ban step of the Strict profile installs `epel-release` first. Install `epel-release` yourself, then run the script again |
| The run stops at a question in an automated session | Run the script in a terminal, and answer the question |
