# Factory reset Linux

A factory reset erases the computer and gives you a clean system. It is the
surest way to remove malware you suspect is there. Doing it twice a year also
proves that your backups work. Plan for about 90 minutes.

## 1. Before you wipe

- **Password manager:** everything you need is in it, and you can log in from
  another device.
- **Two-factor:** codes must not live only on this computer. Use hardware
  keys, with two registered per account. Keep recovery codes on an encrypted
  drive.
- **Keys and secrets:** `~/.ssh`, `~/.gnupg`, API tokens, `.env` files, VPN
  configs. Copy them to an encrypted drive, never to a plain cloud folder.
- **Files:** documents and photos are in your cloud drive or backup. Open the
  backup on another device to check it.
- **Code:** every repository is pushed and has a clean `git status`.
- **Setup:** save your package list and dotfiles.
- **Sync services:** sign out of Google Drive, Nextcloud, Dropbox and the like.

For help with keys and two-factor, see the
[Opsek key management guide](https://opsek.github.io/holy-opsek/).

## 2. Erase and reinstall

1. Download your distribution from its official site
   ([Ubuntu](https://ubuntu.com/download),
   [Fedora](https://fedoraproject.org/),
   [Debian](https://www.debian.org/distrib/)) and check its checksum.
2. Write it to a USB stick with [balenaEtcher](https://etcher.balena.io/) or
   `dd`.
3. Boot from the USB stick and choose **Erase disk and install**. Turn on
   full-disk encryption (LUKS) with a new passphrase.

If the old system was encrypted, the new install makes the old data
unreadable. If it wasn't, or if you will give the computer away, wipe the
disk first, from the USB stick's live session (not from the installed
system). Find the disk name with `lsblk`, then:

| Disk type | Command |
|---|---|
| NVMe SSD | `sudo nvme format /dev/nvme0n1 --ses=1` (package `nvme-cli`) |
| SATA SSD | `sudo hdparm --user-master u --security-set-pass p /dev/sdX`, then `sudo hdparm --user-master u --security-erase p /dev/sdX`. If `hdparm -I /dev/sdX` shows "frozen", suspend and wake the computer first |
| Hard disk | `sudo shred -v -n 1 -z /dev/sdX` |

These commands erase the whole disk. Check the name twice.

## 3. After the wipe

Don't restore a full disk image: it would bring back whatever you were trying
to remove.

1. Install Opsek Hardening and apply the Recommended profile (see
   [README.md](README.md)).
2. Install your password manager and register your hardware keys.
3. Install packages when you need them, not all at once.
4. Copy back files when you need them.
5. Restore keys only where needed, with tight permissions (`chmod 600` for
   SSH private keys).
