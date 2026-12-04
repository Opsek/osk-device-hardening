# Opsek Hardening for Windows (GUI)

WinUI 3 desktop app that wraps `windows/hardening-windows.ps1`. The script
remains the audited source of truth: the GUI runs it and renders the `-Json`
event stream. It does not reimplement checks.

## Layout

| Project | TFM | Role |
|---|---|---|
| `src/OpsekHardening.Domain` | `net8.0` | Entities, 22 module catalog, use cases, abstractions |
| `src/OpsekHardening.Data` | `net8.0` | PowerShell bridge, JSON parser, System Restore, settings, updates |
| `src/OpsekHardening.Localization` | `net8.0` | EN/FR/ES/PT/DE string tables (language applies after restart) |
| `src/OpsekHardening.DesignSystem` | `net8.0-windows` | Tokens, type scale, control styles |
| `src/OpsekHardening.Features` | `net8.0-windows` | Dashboard, Modules, Restore points and Settings (MVVM) |
| `src/OpsekHardening.App` | `net8.0-windows` | Shell, title bar, composition root |
| `tests/OpsekHardening.Domain.Tests`, `tests/OpsekHardening.Data.Tests` | `net8.0` | xUnit suites for Domain and Data (any OS) |
| `tests/OpsekHardening.Features.Tests` | `net8.0-windows` | xUnit suites for the view models (Windows) |

## Build

WinUI projects need a Windows host with the .NET 8 SDK and Windows App SDK
workloads. Primary target: x64, Windows 11 (build 22000+).

```powershell
dotnet build OpsekHardening.sln -c Release -p:Platform=x64

dotnet publish src/OpsekHardening.App -c Release -r win-x64 --self-contained true `
  -p:Platform=x64 -p:WindowsPackageType=None -p:WindowsAppSDKSelfContained=true `
  -o "$env:USERPROFILE\Desktop\Opsek Hardening"

dotnet run --project src/OpsekHardening.App -c Release -p:Platform=x64
```

Domain, Data, Localization, and tests build on any OS:

```bash
dotnet test tests/OpsekHardening.Domain.Tests
dotnet test tests/OpsekHardening.Data.Tests
```

The view model tests need Windows:

```powershell
dotnet test tests/OpsekHardening.Features.Tests -p:Platform=x64 -r win-x64
```

`CatalogScriptIntegrityTests` fails if the GUI catalog drifts from the
script `$Modules` registry.

## App icon and file Properties

Unpackaged WinUI needs both MSBuild PE metadata and a runtime window icon
([title bar icon](https://learn.microsoft.com/windows/apps/develop/title-bar),
[ApplicationIcon](https://learn.microsoft.com/dotnet/core/project-sdk/msbuild-props#applicationicon)):

| Surface | How |
|---------|-----|
| Explorer icon + Details tab | `ApplicationIcon` + `Company` / `Product` / `FileVersion` / … in `Directory.Build.props` |
| Title bar / taskbar | `AppWindow.SetIcon` on `Assets\AppIcon.ico` next to the EXE |
| Asset source | Same iris mark as macOS `AppIcon.appiconset` → `Assets\AppIcon.ico` |

Bump `Version` / `FileVersion` / `InformationalVersion` together in
`Directory.Build.props` when shipping.

## Privileges

The app manifest requests `requireAdministrator`, so UAC runs at launch.
Hardening still goes through `ElevatedPowerShellSession` and
`hardening-windows.ps1 -Json`.

1. The session creates a fresh folder under `%WINDIR%\SystemTemp` (or
   `%WINDIR%\Temp`) that only Administrators and SYSTEM can read or write,
   writes there a wrapper `.ps1` that redirects streams to an output file in
   the same folder, then starts Windows PowerShell. Live output is tailed
   every 120 ms (elevated child stdout cannot be redirected to the parent
   when launched with `ShellExecute`). A same-user process can neither swap
   the wrapper nor add results to the output. An inline guard resets `PSModulePath` to the system
   module folders, reads the wrapper once, checks its SHA-256 and runs
   those bytes from memory.
   The script is embedded in `OpsekHardening.Data` at build time and is not
   copied next to the exe. The wrapper carries its bytes, covered by the
   guard's check of the wrapper; the elevated side writes them to a new folder under
   `%WINDIR%\SystemTemp` (or `%WINDIR%\Temp`) that only Administrators and
   SYSTEM can write, runs that copy and deletes the folder afterwards.
2. `-Json` adds machine-readable event lines (`start`, `result`, `applied`,
   `error`, `summary`). `AuditJsonParser` keeps only JSON object lines.
3. Applying N modules uses one session: optional `Checkpoint-Computer`,
   then `-Harden -Module <alias>` per selection. Creation is confirmed by
   a new sequence number, and the temporary frequency override is removed.

Scans and applies start only after an explicit user click. The Restore
points page refreshes its read-only inventory when the user opens the tab.

## Restore points

Rollback uses System Restore. The in-app action calls
`SystemRestore.Restore`, verifies the return value, then schedules the
required Windows reboot. The Restore points page reads
`GetLastRestoreStatus` after reboot and surfaces a failed or interrupted
outcome. `rstrui.exe` remains available as the native fallback.

## Logs and settings

- Logs: `%APPDATA%\Opsek Hardening\Logs`
- Settings: `%APPDATA%\Opsek Hardening\settings.json`
- Existing `%APPDATA%\OPSEK\Security\settings.json` is copied forward on
  first successful app launch.

Disk Encryption is check-only in this release. The app reports the real
system-volume state, opens native Windows encryption settings, and offers
localized Microsoft Support instructions. It never logs recovery secrets or
enables BitLocker from bulk Apply.

## Known v1 limitations

- No MDM screen: out of scope for v1.
- The app runs as Administrator with the user's environment. Release builds
  ignore `DOTNET_STARTUP_HOOKS`, but the .NET runtime still honours its
  profiler variables (`CORECLR_ENABLE_PROFILING`, `CORECLR_PROFILER_PATH`),
  so a process of the same user that sets them can load a DLL into the app.
  Closing that needs a launcher that starts the app with a clean environment.
