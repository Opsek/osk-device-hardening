# Build the Windows app

This guide is for people who build the Opsek Hardening app for Windows from
source. The app is a WinUI 3 app that runs `windows/hardening-windows.ps1`.
To use the app, read the [Windows guide](../README.md). To learn how the app
runs the script, read [How the Windows app runs the script](architecture.md).

## Requirements

- Windows 11, build 22000 or later.
- The .NET 8 SDK.

## Build and run the app

Run these commands in PowerShell, from `windows/GUI`.

1. Build the solution.

   ```powershell
   dotnet build OpsekHardening.sln -c Debug -p:Platform=x64
   ```

2. Publish a self-contained app to `.\publish`.

   ```powershell
   dotnet publish src/OpsekHardening.App -c Debug -r win-x64 --self-contained true `
   	-p:Platform=x64 -p:WindowsPackageType=None -p:WindowsAppSDKSelfContained=true `
   	-o .\publish
   ```

3. Copy the `publish` folder to a folder that only administrators can change,
   such as `C:\Program Files\Opsek Hardening`. The app runs as administrator,
   so a user who can change its files can run code as administrator.
4. Start `OpsekHardening.exe` from that folder.

Use `-c Debug` until the release keys are pinned. A Release build of
`OpsekHardening.App` fails while
`src/OpsekHardening.Data/Updates/ReleaseSigningKey.cs` has no key.
[Release Opsek Hardening](../../docs/RELEASING.md) explains how to pin them.

For ARM64, build and publish the `src/OpsekHardening.App` project with
`-p:Platform=ARM64 -r win-arm64`. The solution has x64 configurations only.

## Run the tests

```powershell
dotnet test tests/OpsekHardening.Domain.Tests
dotnet test tests/OpsekHardening.Data.Tests
dotnet test tests/OpsekHardening.Features.Tests -p:Platform=x64 -r win-x64
```

The Domain and Data tests run on any operating system. The Features tests
need Windows. `CatalogScriptIntegrityTests` fails when the module catalog of
the app and the `$Modules` list of the script differ.

## Projects

| Project | Target | Contents |
|---|---|---|
| `src/OpsekHardening.Domain` | `net8.0` | Entities, the module catalog and the use cases |
| `src/OpsekHardening.Data` | `net8.0` | The PowerShell runner, the JSON parser, System Restore, settings and updates |
| `src/OpsekHardening.Localization` | `net8.0` | The strings in English, French, Spanish, Portuguese and German |
| `src/OpsekHardening.DesignSystem` | `net8.0-windows10.0.22000.0` | Colors, the type scale and control styles |
| `src/OpsekHardening.Features` | `net8.0-windows10.0.22000.0` | The Dashboard, Modules, Restore points and Settings screens |
| `src/OpsekHardening.App` | `net8.0-windows10.0.22000.0` | The window, navigation and the composition root |
| `tests/*` | | xUnit tests |

## Set the version

The app shows the `InformationalVersion` of `Directory.Build.props`. Change
these values together:

- `Version`, `AssemblyVersion`, `FileVersion` and `InformationalVersion` in
  `Directory.Build.props`.
- The `assemblyIdentity` version in `src/OpsekHardening.App/app.manifest`.

[Release Opsek Hardening](../../docs/RELEASING.md) gives the commands.
