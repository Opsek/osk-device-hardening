# Opsek Hardening for Windows: building the app

This is the WinUI 3 app that runs `windows/hardening-windows.ps1`. The script
does the checks and the changes. The app runs it with `-Json` and shows the
events it prints. Users start with [../README.md](../README.md).

## Projects

| Project | Target | Contents |
|---|---|---|
| `src/OpsekHardening.Domain` | `net8.0` | Entities, the module catalog, use cases |
| `src/OpsekHardening.Data` | `net8.0` | PowerShell runner, JSON parser, System Restore, settings, updates |
| `src/OpsekHardening.Localization` | `net8.0` | English, French, Spanish, Portuguese and German strings |
| `src/OpsekHardening.DesignSystem` | `net8.0-windows` | Colors, type scale, control styles |
| `src/OpsekHardening.Features` | `net8.0-windows` | Dashboard, Modules, Restore points and Settings screens |
| `src/OpsekHardening.App` | `net8.0-windows` | Window, navigation, composition root |
| `tests/*` | | xUnit tests. Domain and Data run on any OS; Features needs Windows |

## Build and test

You need Windows 11 (build 22000 or later) with the .NET 8 SDK.

```powershell
dotnet build OpsekHardening.sln -c Release -p:Platform=x64

dotnet publish src/OpsekHardening.App -c Release -r win-x64 --self-contained true `
  -p:Platform=x64 -p:WindowsPackageType=None -p:WindowsAppSDKSelfContained=true `
  -o .\publish

dotnet test tests/OpsekHardening.Domain.Tests
dotnet test tests/OpsekHardening.Data.Tests
dotnet test tests/OpsekHardening.Features.Tests -p:Platform=x64 -r win-x64
```

On ARM64, use `-p:Platform=ARM64 -r win-arm64`. `CatalogScriptIntegrityTests`
fails when the app's module catalog and the script's `$Modules` list differ.

A Release build of `OpsekHardening.App` fails while no release signing key is
pinned in `src/OpsekHardening.Data/Updates/ReleaseSigningKey.cs` (see
[docs/RELEASING.md](../../docs/RELEASING.md)). Use `-c Debug` until then.

The version shown in the app and in the file properties comes from
`Directory.Build.props`. Change `Version`, `FileVersion` and
`InformationalVersion` together.

## How the app runs the script

The app requires Administrator, so Windows asks for approval when it starts.
Each run works like this:

1. The app creates a new folder under `%WINDIR%\SystemTemp` (or
   `%WINDIR%\Temp`) that only Administrators and SYSTEM can open.
2. It writes a small wrapper script there and starts Windows PowerShell.
   An inline guard resets `PSModulePath` to the system folders, checks the
   wrapper's SHA-256 and runs it from memory.
3. The hardening script is embedded in `OpsekHardening.Data` at build time.
   The wrapper writes it to another admin-only folder, runs it, and deletes
   the folder.
4. Output goes to a file in the first folder, and the app reads it every
   120 ms.

A process running as the user can't swap the scripts or add fake results.
Scans and applies start only when the user clicks.

## Restore points

Rollback uses System Restore. Restoring calls `SystemRestore.Restore`, checks
the result and schedules the restart Windows needs. After the restart, the
Restore points screen reads `GetLastRestoreStatus` and shows any failure.
`rstrui.exe` remains the fallback.

## Files

| What | Where |
|---|---|
| Settings | `%APPDATA%\Opsek Hardening\settings.json` |
| Script logs | `%APPDATA%\Opsek Hardening\Logs` |

## Known limitation

The app runs as Administrator with the user's environment. Release builds
ignore `DOTNET_STARTUP_HOOKS`. The .NET runtime still honours its profiler
variables (`CORECLR_ENABLE_PROFILING`, `CORECLR_PROFILER_PATH`), so a process
running as the same user can set them and load a DLL into the app. Closing
this needs a launcher that starts the app with a clean environment.
