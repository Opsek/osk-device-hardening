using OpsekHardening.Data.Audit;
using OpsekHardening.Data.PowerShell;
using Xunit;

namespace OpsekHardening.Data.Tests;

/// <summary>
/// The elevated side must only run script bytes the app pinned, from a
/// folder a same-user process cannot write.
/// </summary>
public class HardeningScriptTests
{
    private static readonly HardeningScript Script = new("Write-Output 'test script'"u8.ToArray());

    [Fact]
    public void EmbeddedScript_IsTheRepositoryScript()
    {
        var embedded = ScriptLocator.ReadHardeningScript();

        Assert.Equal(File.ReadAllBytes(RepoScript.Path), embedded.Bytes);
    }

    [Fact]
    public void WrapRun_CarriesExactlyTheEmbeddedBytes()
    {
        var body = Script.WrapRun("& $opsekScript -Audit -Json");

        Assert.Contains($"FromBase64String('{Convert.ToBase64String(Script.Bytes)}')", body);
    }

    [Fact]
    public void WrapRun_StagesInAnAdminOnlyFolderBeforeRunningAndCleansUp()
    {
        var body = Script.WrapRun("& $opsekScript -Audit -Json");

        var decode = body.IndexOf("FromBase64String", StringComparison.Ordinal);
        var create = body.IndexOf("CreateDirectory($opsekStage, $opsekAcl)", StringComparison.Ordinal);
        var write = body.IndexOf("WriteAllBytes", StringComparison.Ordinal);
        var run = body.IndexOf("& $opsekScript -Audit -Json", StringComparison.Ordinal);
        var cleanup = body.IndexOf("} finally {", run, StringComparison.Ordinal);
        Assert.True(decode < create && create < write && write < run && run < cleanup);

        // Inheritance cut, then only Administrators (S-1-5-32-544) and SYSTEM (S-1-5-18).
        Assert.Contains("SetAccessRuleProtection($true, $false)", body);
        Assert.Contains("@('S-1-5-32-544', 'S-1-5-18')", body);
        // The folder comes from the Windows known folder, never from %TEMP% or another inherited variable.
        Assert.Contains("GetFolderPath('Windows')", body);
        Assert.DoesNotContain("$env:", body);
        Assert.DoesNotContain("GetTempPath", body);
    }

    [Fact]
    public void WrapRun_AbortsBeforeRunningWhenStagingFails()
    {
        var body = Script.WrapRun("& $opsekScript -Audit -Json");

        var abort = body.IndexOf("exit 92", StringComparison.Ordinal);
        Assert.True(abort >= 0 && abort < body.IndexOf("& $opsekScript", StringComparison.Ordinal));
    }

    [Fact]
    public void AuditBody_RunsTheStagedCopy()
    {
        var body = HardeningScriptAuditService.BuildBody(Script);

        Assert.Contains("& $opsekScript -Audit -Json", body);
        Assert.Contains(Convert.ToBase64String(Script.Bytes), body);
    }
}
