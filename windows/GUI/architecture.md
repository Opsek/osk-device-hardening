# How the Windows app runs the script

The Windows app doesn't check or change settings itself.
`windows/hardening-windows.ps1` does the checks and the changes. The app runs
the script with `-Json`, and shows the events that the script prints. This
page explains how the app runs the script as administrator, and where the
limits of that design are.

## Elevation

The app manifest requires administrator rights, so Windows asks for approval
each time the app starts. Every process that the app starts then runs as
administrator too. For this reason, the app never runs a script file that a
normal user can change.

## Each run

A scan or an apply starts only after a click. After an apply, the app starts
a new scan by itself. Each run works like this:

1. The app creates a new folder under the `SystemTemp` folder of Windows, or
   under `Temp` if `SystemTemp` doesn't exist. Only Administrators and SYSTEM
   can open the new folder.
2. The app writes a small wrapper script to that folder, and starts Windows
   PowerShell. An inline guard resets `PSModulePath` to the system folders.
   It checks the SHA-256 of the wrapper, and runs the wrapper from memory.
3. The hardening script is embedded in `OpsekHardening.Data` at build time.
   The wrapper writes it to a second folder that only administrators can
   open. It runs the script, then deletes that folder.
4. The script writes its output to a file in the first folder. The app reads
   that file every 120 ms.

A scan runs the script once with `-Audit -Json`. An apply runs a separate
PowerShell process for each module, with `-Harden -Module <name> -Json -Force`.
A preview uses `-Audit` instead of `-Harden`.

With this design, a process that runs as the user can't replace the script or
add false results. The embedded script is only as safe as the folder of the
app, so install the app in a folder that only administrators can change.

## Restore points

Rollback uses System Restore. Before an apply, the app can create a restore
point. If the point can't be created, the apply still runs. To restore a
point, the app calls `SystemRestore.Restore`, checks the result, and restarts
Windows after 15 seconds.

Each time the **Restore points** screen opens, it reads the result of the last
restore with `GetLastRestoreStatus`, and shows any failure. The
**Open System Restore** button starts `rstrui.exe` as a fallback.

## Files

| What | Where |
|---|---|
| Settings | `%APPDATA%\Opsek Hardening\settings.json` |
| Script logs | `%APPDATA%\Opsek Hardening\Logs` |
| Crash log | `%APPDATA%\Opsek Hardening\Logs\application-crash.log` |

## Known limitation

The app runs as administrator, with the environment of the user. Release
builds ignore `DOTNET_STARTUP_HOOKS`. The .NET runtime still reads its
profiler variables, `CORECLR_ENABLE_PROFILING` and `CORECLR_PROFILER_PATH`. A
process that runs as the same user can set them, and load a DLL into the app.
A launcher that starts the app with a clean environment would close this gap.
