# Factory reset a Mac

A factory reset erases the Mac and gives you a clean macOS. It is the surest
way to remove malware you suspect is there. Doing it twice a year also proves
that your backups work. Plan for about 90 minutes.

## 1. Before you wipe

Spend ten minutes deciding what would hurt to lose, then work through this
list.

- **Password manager:** everything you need is in it, and you can log in from
  another device.
- **Two-factor:** codes must not live only on this Mac. Use hardware keys,
  with two registered per account. Keep recovery codes on an encrypted drive,
  not in the password manager.
- **Keys and secrets:** `~/.ssh`, `~/.gnupg`, API tokens (`~/.aws`,
  `~/.config/gh`, `.env` files), VPN profiles. Copy them to an encrypted
  drive or an encrypted disk image, never to a plain cloud folder.
- **Files:** documents, photos and notes are in your cloud drive or backup.
  Open the backup on another device to check it.
- **Code:** every repository is pushed and has a clean `git status`.
- **Setup:** export your app list (`brew list`, `brew list --cask`) and
  dotfiles.
- **Licenses:** sign out of apps that limit the number of devices.

For help with keys and two-factor, see the
[Opsek key management guide](https://opsek.github.io/holy-opsek/).

## 2. Erase and reinstall

**Apple silicon, or Intel with a T2 chip (macOS 12 or later)**

1. Choose **Erase All Content and Settings**: on macOS 13 or later, in System
   Settings > General > Transfer or Reset; on macOS 12, in the System
   Preferences menu.
2. Follow the steps. The Mac signs out of your Apple Account, turns off Find
   My, erases your data and settings, and restarts as new.

**Other Intel Macs**

1. Sign out of your Apple Account: System Settings > your name > Sign Out.
2. Restart and hold **Command-R** until the Apple logo appears.
3. Open **Disk Utility**, select **Macintosh HD**, and click **Erase**
   (choose **Erase Volume Group** if offered). Delete any other internal
   volumes with the minus button.
4. Quit Disk Utility, choose **Reinstall macOS** and follow the steps.

## 3. After the wipe

Don't restore a full backup or a Time Machine image: it would bring back
whatever you were trying to remove.

1. Install Opsek Hardening and apply the Recommended profile.
2. Install your password manager and register your hardware keys.
3. Install apps when you need them, not all at once.
4. Copy back files when you need them.
5. Restore keys only where needed, with tight permissions (`chmod 600` for
   SSH private keys).
