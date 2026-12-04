using OpsekSecurity.Data.Hardening;
using OpsekSecurity.Domain.Entities;
using Xunit;

namespace OpsekSecurity.Data.Tests;

public class HardeningScriptApplyServiceTests
{
    private static readonly HardeningModule Uac = ModuleCatalog.ById("UAC")!;
    private static readonly HardeningModule Firewall = ModuleCatalog.ById("Firewall")!;

    [Fact]
    public void BuildBody_InvokesScriptOncePerModule()
    {
        var body = HardeningScriptApplyService.BuildBody(
            @"C:\repo\hardening-windows.ps1", [Uac, Firewall], createRestorePoint: false);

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
            @"C:\repo\hardening-windows.ps1", [Uac], createRestorePoint: false, dryRun: true);

        Assert.Contains("-Audit -Module 'UAC' -Json", body);
        Assert.DoesNotContain("-Force", body);
        Assert.DoesNotContain("-Harden", body);
    }

    [Fact]
    public void BuildBody_WithRestorePoint_VerifiesCreationInsteadOfTrustingCheckpoint()
    {
        var body = HardeningScriptApplyService.BuildBody(
            @"C:\repo\hardening-windows.ps1", [Uac], createRestorePoint: true);

        Assert.Contains("Checkpoint-Computer", body);
        var checkpointIndex = body.IndexOf("Checkpoint-Computer", StringComparison.Ordinal);
        var moduleIndex = body.IndexOf("-Harden -Module", StringComparison.Ordinal);
        Assert.True(checkpointIndex < moduleIndex,
            "The restore point must be created before any module runs.");
        Assert.Contains("\"event\":\"restorepoint\"", body);
        // The 24h throttle is a warning, so success must be re-verified, not assumed.
        Assert.Contains("Get-ComputerRestorePoint", body);
        Assert.Contains("-WarningVariable", body);
        Assert.Contains("\"status\":\"skipped\"", body);
        Assert.Contains("Sort-Object SequenceNumber", body);
    }

    [Fact]
    public void BuildBody_EscapesSingleQuotesInPaths()
    {
        var body = HardeningScriptApplyService.BuildBody(
            @"C:\O'Brien\hardening-windows.ps1", [Uac], createRestorePoint: false);

        Assert.Contains(@"C:\O''Brien\hardening-windows.ps1", body);
    }
}
