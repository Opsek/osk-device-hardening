using OpsekSecurity.Data.PowerShell;
using Xunit;

namespace OpsekSecurity.Data.Tests;

/// <summary>
/// The elevated interpreter inherits the user's environment. These tests
/// pin the module path reset that keeps a module planted in the user's
/// Documents folder from auto-loading as Administrator.
/// </summary>
public class ElevatedPowerShellSessionTests
{
    private const string Hash = "ABCDEF0123456789";

    [Fact]
    public void Guard_ResetsModulePathBeforeAnyCmdlet()
    {
        var guard = ElevatedPowerShellSession.BuildIntegrityGuard(@"C:\Temp\opsek_run.ps1", Hash);

        Assert.StartsWith(ElevatedPowerShellSession.SystemModulePathCommand, guard);
        var reset = guard.IndexOf("$env:PSModulePath=", StringComparison.Ordinal);
        Assert.True(reset < guard.IndexOf("Test-Path", StringComparison.Ordinal));
        Assert.True(reset < guard.IndexOf("Get-FileHash", StringComparison.Ordinal));
    }

    [Fact]
    public void ModulePath_IsBuiltFromSystemLocationsOnly()
    {
        var command = ElevatedPowerShellSession.SystemModulePathCommand;

        Assert.Contains("$PSHOME", command);
        Assert.Contains("GetFolderPath('ProgramFiles')", command);
        // The only environment variable touched is the one being replaced:
        // inherited variables (USERPROFILE, ProgramFiles, PSModulePath) are user controlled.
        Assert.Equal(1, CountOccurrences(command, "$env:"));
        Assert.DoesNotContain("GetEnvironmentVariable", command);
        Assert.DoesNotContain("Documents", command, StringComparison.OrdinalIgnoreCase);
    }

    [Fact]
    public void Guard_HasNoDoubleQuotes()
    {
        // It is embedded in the -Command "..." argument of the runas launch.
        var guard = ElevatedPowerShellSession.BuildIntegrityGuard(@"C:\Temp\O'Brien\opsek_run.ps1", Hash);

        Assert.DoesNotContain("\"", guard);
        Assert.Contains(@"C:\Temp\O''Brien\opsek_run.ps1", guard);
    }

    [Fact]
    public void Script_ResetsModulePathBeforeItsFirstCmdlet()
    {
        // CLI runs and the GUI's per-module children start the script directly.
        var text = File.ReadAllText(ScriptLocator.LocateHardeningScript());

        var reset = text.IndexOf("$env:PSModulePath =", StringComparison.Ordinal);
        Assert.True(reset >= 0, "The script must reset PSModulePath.");
        Assert.True(reset < text.IndexOf("Write-Host", StringComparison.Ordinal));
        Assert.True(reset < text.IndexOf("Get-CimInstance", StringComparison.Ordinal));
        Assert.True(reset < text.IndexOf("Write-Error", StringComparison.Ordinal));
    }

    private static int CountOccurrences(string text, string value)
    {
        var count = 0;
        for (var i = text.IndexOf(value, StringComparison.Ordinal); i >= 0; i = text.IndexOf(value, i + value.Length, StringComparison.Ordinal))
        {
            count++;
        }

        return count;
    }
}
