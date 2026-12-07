# Factory reset a Mac

A factory reset erases the Mac and installs a clean copy of macOS. It is the
surest way to remove malware that you suspect is on the Mac. A reset twice a
year also proves that your backups work. Plan for about 90 minutes.

## Before you erase

Take ten minutes to decide what would hurt to lose. Then make sure that each
item in this list is true.

- Password manager: it holds everything you need, and you can log in to
  it from another device.
- Two-factor authentication: no code exists only on this Mac. Use
  hardware keys, with two keys registered for each account. Keep recovery
  codes on an encrypted drive, not in the password manager.
- Keys and secrets: you copied `~/.ssh`, `~/.gnupg`, your API tokens and
  your VPN profiles to an encrypted drive or an encrypted disk image. API
  tokens are in places such as `~/.aws`, `~/.config/gh` and `.env` files. Never copy
  them to an unencrypted cloud folder.
- Files: your documents, photos and notes are in your cloud drive or your
  backup. You opened the backup on another device to check it.
- Code: you pushed every repository, and `git status` shows no changes.
- Setup: you saved your app list (`brew list` and `brew list --cask`) and
  your dotfiles.
- Licenses: you signed out of the apps that limit the number of devices.

For help with keys and two-factor authentication, read the
[Opsek key management guide](https://opsek.github.io/holy-opsek/).

## Erase and reinstall

The steps depend on the chip of the Mac.

### Apple silicon, or Intel with a T2 chip

These Macs need macOS 12 or later for this procedure.

1. Open **Erase All Content and Settings**. On macOS 13 or later, it is in
   **System Settings** > **General** > **Transfer or Reset**. On macOS 12, it
   is in the **System Preferences** menu.
2. Follow the steps on the screen.

The Mac signs out of your Apple Account and turns off Find My. Then it erases
your data and settings and restarts as a new Mac.

### Other Intel Macs

1. Sign out of your Apple Account in **System Settings** > your name >
   **Sign Out**.
2. Restart the Mac, and hold **Command-R** until the Apple logo appears.
3. Open **Disk Utility**, select **Macintosh HD**, and click **Erase**. If
   Disk Utility offers **Erase Volume Group**, click it.
4. Delete the other internal volumes with the minus button.
5. Quit Disk Utility.
6. Click **Reinstall macOS**, and follow the steps on the screen.

## After the reinstall

Don't restore a full backup or a Time Machine backup. A full restore would
bring back what you wanted to remove.

1. Install Opsek Hardening and apply the Recommended profile. The
   [macOS guide](../macos/README.md) gives the steps.
2. Install your password manager, and register your hardware keys.
3. Install each app when you need it, not all at once.
4. Copy back each file when you need it.
5. Restore each key only where you need it, with tight permissions. For an
   SSH private key, run `chmod 600` on the file.
