# Opsek Hardening for Windows

Opsek Hardening checks the security settings of a Windows 11 PC and fixes the
weak ones. On Windows, you run the PowerShell script `hardening-windows.ps1`.

The Windows app ships in a later release, with a signed installer. You can
build the app from source with the [build guide](GUI/README.md). The app runs
the same script, and adds no checks of its own.

The script has no profiles. It checks a set of modules, and `-Harden` fixes
every module that fails, Strict ones included. The app groups the same modules into
the Recommended and Strict profiles. The [Windows reference](reference.md)
lists each module and its profile.

## Before you start

- You need an account in the Administrators group.
- Use Windows PowerShell (`powershell.exe`), which comes with Windows. The
  commands in this guide start it.
- The script creates no restore point. Create a System Restore point before
  you fix anything. See [Undo the changes](#undo-the-changes).
- Read the Strict modules in the [Windows reference](reference.md) before you
  run `-Harden` without `-Module`. Some of them can get in the way of daily
  use:
  - `BlockUSB` stops Windows from installing new removable devices.
  - `SecureDNS` replaces the IPv4 DNS server of each connected network
    adapter with 9.9.9.9 only. A VPN adapter can then lose its internal names.
  - `OneDrive` turns off OneDrive sync, and can uninstall OneDrive. Files
    that are only online stay in OneDrive, but you can't open them from
    this PC.
  - `CFA` can block trusted apps from changing your documents.
  - `ScreenTimeout` turns the screen off after one minute.
- On Windows 11 21H2, `LSAProtection` turns LSA protection on with a UEFI lock.
  System Restore can't undo it then.

## Check your PC

1. Open the Start menu, and type `PowerShell`.
2. Right-click **Windows PowerShell**, and click **Run as administrator**.
3. Go to a folder for the script, and download it. Read the script before
   you run it.

   ```powershell
   Invoke-WebRequest -Uri "https://raw.githubusercontent.com/Opsek/osk-device-hardening/main/windows/hardening-windows.ps1" -OutFile ".\hardening-windows.ps1"
   ```

4. Run the check.

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\hardening-windows.ps1 -Audit
   ```

The script shows one result for each module:

| Result | Meaning |
|---|---|
| `OK` | The setting is secure |
| `WARN` | The setting needs your attention. `-Harden` doesn't change it |
| `FAIL` | The setting is weak. `-Harden` fixes it, if a script can |
| `NA` | The module doesn't apply to this PC |

The check changes no setting. It writes a log to
`%APPDATA%\Opsek Hardening\Logs`.

## Fix the failing settings

`-Harden` changes only the modules whose result is `FAIL`.

- To fix one module, add `-Module` with the module name:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\hardening-windows.ps1 -Harden -Module Firewall
   ```

- To fix the modules of the Recommended profile only, run them one at a time:

   ```powershell
   foreach ($m in 'UAC','Firewall','ASLR','SEHOP','DefenderHealth','WindowsUpdate','SMBv1','PasswordOnWake','FileExtensions','WindowsCopilot') {
   	powershell -NoProfile -ExecutionPolicy Bypass -File .\hardening-windows.ps1 -Harden -Module $m
   }
   ```

- To fix every failing module, Strict ones included, run `-Harden` alone:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\hardening-windows.ps1 -Harden
   ```

The script asks before it changes `OneDrive`, `BlockUSB`, `SecureDNS` and
`CFA`. For `SecureDNS`, it asks once, then once for each connected network
adapter. To answer Yes to every question, add `-Force`.

Restart the PC when the run is complete. Memory integrity, Credential Guard,
LSA protection and the SMBv1 removal take effect after a restart. Controlled
folder access can also need one.

### Read the result

The script exits with `1` when a module fails. A module fails when its check
stops with an error, or when its fix is declined or fails. It also fails when
its check still fails after the fix. The log then ends with a
`Failed modules` line that names the modules.

A script can't turn on Secure Boot or disk encryption. Turn them on yourself,
as [Change these settings yourself](#change-these-settings-yourself) explains.

## Undo the changes

Use the System Restore point that you created before the run.

1. Press Windows+R, type `rstrui.exe`, and press Enter.
2. Choose the restore point, and follow the steps.

Windows restarts to restore the point. System Restore can't undo these
changes:

- An uninstalled OneDrive. Install it again from Microsoft.
- LSA protection on Windows 11 21H2, because of the UEFI lock.

Without a restore point, change each setting back yourself. The
[Windows reference](reference.md) gives the setting that each module changes.

## Use the app

The app needs Windows 11. Build it first with the [build guide](GUI/README.md).

> **Warning:** the app answers Yes to every question of the script. When you
> apply the Strict modules, the app uninstalls OneDrive and blocks new USB
> devices. It also sets the DNS of every connected adapter, and turns on
> Controlled folder access.

1. Start the app. Windows asks for administrator approval each time the app
   starts.
2. On **Dashboard**, click **Run security scan**.
3. On **Modules**, choose **Recommended** or **Strict**. You can also click
   single modules to build a **Custom** set.
4. Click **Apply**.
5. For a full Strict set, type `STRICT` to confirm.
6. If the app asks **Create a restore point?**, click
   **Create restore point**.
7. Click **Apply** to make the changes, or **Preview (dry run)** to see what
   would change.

If Windows can't create the restore point, the app still applies the
changes. The result then shows **Skipped** next to **Restore point**.

The app runs a new scan after the apply. To set what the app does about
restore points, open **Settings** > **Behavior** >
**Restore point before applying**. The default is **Ask every time**.

To undo an apply:

1. Save your work. The restore restarts Windows and closes open apps.
2. Open **Restore points**.
3. Click **Restore** next to the point.
4. Click **Restore and restart**.

Windows restarts after 15 seconds. After the restart, **Restore points** shows
whether the restore succeeded. **Create a point** saves a restore point without
an apply. It turns on system protection for drive C: if it is off.

## Change these settings yourself

- Disk encryption. On Windows Home, turn on **Settings** >
  **Privacy & security** > **Device encryption**. This option appears only on
  supported hardware. On Windows Pro, turn on BitLocker. Store the recovery key
  away from the PC.
- Secure Boot. Turn it on in the UEFI firmware settings of the PC.

## Troubleshooting

| Problem | What to do |
|---|---|
| The script stops with `Run as Administrator.` | Start Windows PowerShell with **Run as administrator** |
| The script stops with `Module '<name>' not found.` | Use a module name from the [Windows reference](reference.md) |
| `Credential Guard` shows `NA` | Credential Guard needs Windows Enterprise or Education |
| `Credential Guard` shows `WARN` | Turn on CPU virtualization in the firmware settings |
| Memory integrity shows `WARN` after a fix | Restart the PC. If the warning stays, update or remove the drivers that **Windows Security** lists as incompatible |
| `SecureDNS` shows `OK`, but your adapter doesn't use 9.9.9.9 | The check passes when any network interface lists 9.9.9.9 |
| The script exits with `1` | Read the `Failed modules` line at the end of the log |
