using OpsekHardening.Data.Hardening;
using OpsekHardening.Data.PowerShell;
using OpsekHardening.Domain.Entities;
using Xunit;

namespace OpsekHardening.Data.Tests;

public class HardeningScriptApplyServiceTests
{
    private static readonly HardeningModule Uac = ModuleCatalog.ById("UAC")!;
    private static readonly HardeningModule Firewall = ModuleCatalog.ById("Firewall")!;
    private static readonly HardeningScript Script = new("Write-Output 'test script'"u8.ToArray());

    [Fact]
    public void BuildBody_InvokesScriptOncePerModule()
    {
        var body = HardeningScriptApplyService.BuildBody(
            Script, [Uac, Firewall], createRestorePoint: false);

        Assert.Contains("-Harden -Module 'UAC' -Json -Force", body);
        Assert.Contains("-Harden -Module 'Firewall' -Json -Force", body);
        Assert.DoesNotContain("Checkpoint-Computer", body);
        // Each module runs in its own powershell.exe child: the script ends in
        // "exit", so a shared host would cut the rest of the batch short.
        // It is resolved from $PSHOME: PATH comes from the user's environment.
        Assert.Contains("& \"$PSHOME\\powershell.exe\" -NoProfile", body);
        Assert.DoesNotContain("\npowershell ", "\n" + body);
    }

    [Fact]
    public void BuildBody_DryRun_UsesAuditWithoutForce()
    {
        var body = HardeningScriptApplyService.BuildBody(
            Script, [Uac], createRestorePoint: false, dryRun: true);

        Assert.Contains("-Audit -Module 'UAC' -Json", body);
        // No -Force on the module line (the staging cleanup uses Remove-Item -Force).
        Assert.DoesNotContain("-Json -Force", body);
        Assert.DoesNotContain("-Harden", body);
    }

    [Fact]
    public void BuildBody_WithRestorePoint_VerifiesCreationInsteadOfTrustingCheckpoint()
    {
        var body = HardeningScriptApplyService.BuildBody(
            Script, [Uac], createRestorePoint: true);

        Assert.Contains("Checkpoint-Computer", body);
        var checkpointIndex = body.IndexOf("Checkpoint-Computer", StringComparison.Ordinal);
        var moduleIndex = body.IndexOf("-Harden -Module", StringComparison.Ordinal);
        Assert.True(checkpointIndex < moduleIndex,
            "The restore point must be created before any module runs.");
        Assert.Contains("\"event\":\"restorepoint\"", body);
        // The 24-hour throttle is only a warning, so success must be checked again, not assumed.
        Assert.Contains("Get-ComputerRestorePoint", body);
        Assert.Contains("-WarningVariable", body);
        Assert.Contains("\"status\":\"skipped\"", body);
        Assert.Contains("Sort-Object SequenceNumber", body);
    }

    [Fact]
    public void BuildBody_RunsTheStagedCopyOnly()
    {
        var body = HardeningScriptApplyService.BuildBody(Script, [Uac, Firewall], createRestorePoint: false);

        Assert.Contains($"-File {HardeningScript.PathVariable} -Harden -Module 'UAC'", body);
        Assert.Contains($"-File {HardeningScript.PathVariable} -Harden -Module 'Firewall'", body);
        Assert.DoesNotContain(ScriptLocator.ScriptFileName + "' -Harden", body);
    }

    [Fact]
    public void BuildBody_StagesBeforeTheRestorePointAndCleansUpAfter()
    {
        var body = HardeningScriptApplyService.BuildBody(Script, [Uac], createRestorePoint: true);

        var staging = body.IndexOf("WriteAllBytes", StringComparison.Ordinal);
        var checkpoint = body.IndexOf("Checkpoint-Computer", StringComparison.Ordinal);
        var cleanup = body.LastIndexOf("Remove-Item -LiteralPath $opsekStage", StringComparison.Ordinal);
        Assert.True(staging >= 0 && staging < checkpoint, "Staging must come before the restore point.");
        Assert.True(cleanup > body.IndexOf("-Harden -Module", StringComparison.Ordinal));
    }
}
