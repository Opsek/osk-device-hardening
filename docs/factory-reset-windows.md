# Factory reset Windows 11

A factory reset erases the PC and installs a clean copy of Windows. It is the
surest way to remove malware that you suspect is on the PC. A reset twice a
year also proves that your backups work. Plan for about 90 minutes.

## Before you erase

Make sure that each item in this list is true.

- Password manager: it holds everything you need, and you can log in to
  it from another device.
- Two-factor authentication: no code exists only on this PC. Use hardware
  keys, with two keys registered for each account. Keep recovery codes on an
  encrypted drive.
- Keys and secrets: you copied your SSH keys, API tokens, `.env` files and
  VPN profiles to an encrypted drive. Never copy them to an unencrypted cloud
  folder.
- Files: your documents and photos are in your cloud drive or your
  backup. You opened the backup on another device to check it.
- BitLocker: if the drive is encrypted, you saved its recovery key. Get
  it from [your Microsoft account](https://account.microsoft.com/devices/recoverykey)
  or from **Settings**.
- Licenses: you signed out of the apps that limit the number of devices.

For help with keys and two-factor authentication, read the
[Opsek key management guide](https://opsek.github.io/holy-opsek/).

## Erase and reinstall

1. Open **Settings** > **System** > **Recovery**, and click **Reset PC**.
2. Choose **Remove everything**.
3. Choose **Cloud download**. Windows then downloads a fresh copy from
   Microsoft, and doesn't use the files on this PC.
4. Under **Change settings**, turn on **Clean data**.
5. If no other internal drive of the PC holds data that must stay, turn on
   **Delete files from all drives**. This option erases all the internal
   drives.
6. Confirm.

The PC restarts several times. The reset is complete when the Windows setup
screen appears.

## After the reinstall

Don't restore a full system image. A full restore would bring back what you
wanted to remove.

1. Install Opsek Hardening and apply the Recommended profile. The
   [Windows guide](../windows/README.md) gives the steps.
2. Install your password manager, and register your hardware keys.
3. Install each app when you need it, not all at once.
4. Copy back each file when you need it.
