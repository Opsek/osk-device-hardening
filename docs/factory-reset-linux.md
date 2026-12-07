# Factory reset Linux

A factory reset erases the computer and installs a clean system. It is the
surest way to remove malware that you suspect is on the computer. A reset
twice a year also proves that your backups work. Plan for about 90 minutes.

## Before you erase

Make sure that each item in this list is true.

- Password manager: it holds everything you need, and you can log in to
  it from another device.
- Two-factor authentication: no code exists only on this computer. Use
  hardware keys, with two keys registered for each account. Keep recovery
  codes on an encrypted drive.
- Keys and secrets: you copied `~/.ssh`, `~/.gnupg`, API tokens, `.env`
  files and VPN configuration files to an encrypted drive. Never copy them to
  an unencrypted cloud folder.
- Files: your documents and photos are in your cloud drive or your
  backup. You opened the backup on another device to check it.
- Code: you pushed every repository, and `git status` shows no changes.
- Setup: you saved your package list and your dotfiles.
- Sync services: you signed out of Google Drive, Nextcloud, Dropbox and
  the other sync services.

For help with keys and two-factor authentication, read the
[Opsek key management guide](https://opsek.github.io/holy-opsek/).

## Erase and reinstall

1. Download your distribution from its official site, and check its
   checksum. The sites are [Ubuntu](https://ubuntu.com/download),
   [Fedora](https://fedoraproject.org/) and
   [Debian](https://www.debian.org/distrib/).
2. Write the image to a USB stick with
   [balenaEtcher](https://etcher.balena.io/) or `dd`.
3. Start the computer from the USB stick.
4. If the old system was not encrypted, or if you will give the computer
   away, erase the disk first. See [Erase the disk](#erase-the-disk).
5. Start the installer, and choose the option that erases the whole disk.
6. Turn on full-disk encryption (LUKS), with a new passphrase.

If the old system was encrypted, the new installation makes the old data
unreadable.

### Erase the disk

Do this from the live session of the USB stick, not from the installed
system.

> **Warning:** these commands erase the whole disk. Check the disk name twice.

1. Find the disk name with `lsblk`.
2. Run the command for the disk type. Replace `/dev/nvme0n1` or `/dev/sdX`
   with the disk name.

| Disk type | Command |
|---|---|
| NVMe SSD | `sudo nvme format /dev/nvme0n1 --ses=1`. The command is in the `nvme-cli` package |
| SATA SSD | `sudo hdparm --user-master u --security-set-pass p /dev/sdX`, then `sudo hdparm --user-master u --security-erase p /dev/sdX` |
| Hard disk | `sudo shred -v -n 1 -z /dev/sdX` |

If `hdparm -I /dev/sdX` shows `frozen` for a SATA SSD, suspend the computer
and wake it. Then run the `hdparm` commands again.

## After the reinstall

Don't restore a full disk image. A full restore would bring back what you
wanted to remove.

1. Install Opsek Hardening and apply the Recommended profile. The
   [Linux guide](../linux/README.md) gives the steps.
2. Install your password manager, and register your hardware keys.
3. Install each package when you need it, not all at once.
4. Copy back each file when you need it.
5. Restore each key only where you need it, with tight permissions. For an
   SSH private key, run `chmod 600` on the file.
