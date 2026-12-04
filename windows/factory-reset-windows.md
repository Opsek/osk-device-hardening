# Factory reset Windows 11

A factory reset erases the PC and gives you a clean Windows. It is the surest
way to remove malware you suspect is there. Doing it twice a year also proves
that your backups work. Plan for about 90 minutes.

## 1. Before you wipe

- **Password manager:** everything you need is in it, and you can log in from
  another device.
- **Two-factor:** codes must not live only on this PC. Use hardware keys,
  with two registered per account. Keep recovery codes on an encrypted drive.
- **Keys and secrets:** SSH keys, API tokens, `.env` files, VPN profiles.
  Copy them to an encrypted drive, never to a plain cloud folder.
- **Files:** documents and photos are in your cloud drive or backup. Open the
  backup on another device to check it.
- **BitLocker:** if the drive is encrypted, save the recovery key from
  [your Microsoft account](https://account.microsoft.com/devices/recoverykey)
  or from Settings first.
- **Licenses:** sign out of apps that limit the number of devices.

For help with keys and two-factor, see the
[Opsek key management guide](https://opsek.github.io/holy-opsek/).

## 2. Erase and reinstall

1. Open Settings > System > Recovery and click **Reset PC**.
2. Choose **Remove everything**.
3. Choose **Cloud download**. It installs a fresh copy of Windows from
   Microsoft instead of reusing the files on this PC.
4. Under **Change settings**, turn on **Clean data**. **Delete files from all
   drives** also erases the PC's other internal drives, so turn it on only if
   nothing there needs to stay.
5. Confirm. The PC restarts several times and ends at the Windows setup
   screen.

## 3. After the wipe

Don't restore a full system image: it would bring back whatever you were
trying to remove.

1. Install Opsek Hardening and apply the Recommended profile.
2. Install your password manager and register your hardware keys.
3. Install apps when you need them, not all at once.
4. Copy back files when you need them.
