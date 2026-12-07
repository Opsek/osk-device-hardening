using OpsekHardening.Data.PowerShell;
using Xunit;

namespace OpsekHardening.Data.Tests;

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
        Assert.True(reset < guard.IndexOf("ReadAllBytes", StringComparison.Ordinal));
        Assert.True(reset < guard.IndexOf("[scriptblock]::Create", StringComparison.Ordinal));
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
    public void Guard_ReadsTheWrapperOnceAndRunsThoseBytes()
    {
        // Hash-then-run on the file opens it twice, which an oplock holder can
        // answer with different content. The guard must open it once.
        var guard = ElevatedPowerShellSession.BuildIntegrityGuard(@"C:\Temp\opsek_run.ps1", Hash);

        // $f is assigned, then read once. Nothing else touches the file.
        Assert.Equal(2, CountOccurrences(guard, "$f"));
        Assert.Contains("[IO.File]::ReadAllBytes($f)", guard);
        Assert.DoesNotContain("Get-FileHash", guard);
        Assert.DoesNotContain("& $f", guard);
        Assert.Contains("[scriptblock]::Create([Text.Encoding]::UTF8.GetString($b))", guard);
        var check = guard.IndexOf("if($a -ne $e)", StringComparison.Ordinal);
        Assert.True(check >= 0 && check < guard.IndexOf("[scriptblock]::Create", StringComparison.Ordinal));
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
        var text = File.ReadAllText(RepoScript.Path);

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
