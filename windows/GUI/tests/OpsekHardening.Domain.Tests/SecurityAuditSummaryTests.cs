using OpsekHardening.Domain.Entities;
using Xunit;

namespace OpsekHardening.Domain.Tests;

public class SecurityAuditSummaryTests
{
    private static SecurityCheckResult Result(CheckStatus status, ModuleGroup? group = null, string name = "X") =>
        new(name, status, "msg", group);

    [Fact]
    public void Counts_MatchResults()
    {
        var summary = new SecurityAuditSummary(
            [
                Result(CheckStatus.Ok),
                Result(CheckStatus.Ok),
                Result(CheckStatus.Warn),
                Result(CheckStatus.Fail),
            ],
            DateTimeOffset.Now,
            null);

        Assert.Equal(2, summary.OkCount);
        Assert.Equal(1, summary.WarnCount);
        Assert.Equal(1, summary.FailCount);
        Assert.Equal(4, summary.Total);
    }

    [Fact]
    public void Score_CountsWarnAsHalfPass()
    {
        var summary = new SecurityAuditSummary(
            [
                Result(CheckStatus.Ok),
                Result(CheckStatus.Ok),
                Result(CheckStatus.Warn),
                Result(CheckStatus.Fail),
            ],
            DateTimeOffset.Now,
            null);

        // (2 + 0.5) / 4 = 62.5, which rounds to 62 with banker's rounding and to 63
        // otherwise. The test pins the exact value.
        Assert.Equal(62, summary.Score);
    }

    [Fact]
    public void Score_LeavesOutNotApplicable()
    {
        var summary = new SecurityAuditSummary(
            [
                Result(CheckStatus.Ok),
                Result(CheckStatus.Fail),
                Result(CheckStatus.NotApplicable),
            ],
            DateTimeOffset.Now,
            null);

        Assert.Equal(3, summary.Total);
        Assert.Equal(2, summary.ScoredTotal);
        Assert.Equal(1, summary.NotApplicableCount);
        Assert.Equal(50, summary.Score);
    }

    [Fact]
    public void CategoryBreakdown_LeavesOutNotApplicable()
    {
        var summary = new SecurityAuditSummary(
            [
                Result(CheckStatus.Ok, ModuleGroup.AccessControl, "a"),
                Result(CheckStatus.NotApplicable, ModuleGroup.AccessControl, "b"),
            ],
            DateTimeOffset.Now,
            null);

        var tile = summary.CategoryBreakdowns.Single(b => b.Group == ModuleGroup.AccessControl);
        Assert.Equal(1, tile.Total);
        Assert.Equal(1, tile.OkCount);
        Assert.Equal(2, tile.AllResults.Count);
    }

    [Fact]
    public void Score_IsZeroWithNoResults()
    {
        var summary = new SecurityAuditSummary([], DateTimeOffset.Now, null);
        Assert.Equal(0, summary.Score);
    }

    [Fact]
    public void Score_Is100WhenAllPass()
    {
        var summary = new SecurityAuditSummary(
            [Result(CheckStatus.Ok), Result(CheckStatus.Ok)],
            DateTimeOffset.Now,
            null);
        Assert.Equal(100, summary.Score);
    }

    [Fact]
    public void ResultsIn_PutsFailuresFirst()
    {
        var summary = new SecurityAuditSummary(
            [
                Result(CheckStatus.Ok, ModuleGroup.Network, "a"),
                Result(CheckStatus.Fail, ModuleGroup.Network, "b"),
                Result(CheckStatus.Warn, ModuleGroup.Network, "c"),
            ],
            DateTimeOffset.Now,
            null);

        var ordered = summary.ResultsIn(ModuleGroup.Network);
        Assert.Equal(new[] { "b", "c", "a" }, ordered.Select(r => r.ModuleName).ToArray());
    }

    [Fact]
    public void CategoryBreakdowns_CoverEveryGroup()
    {
        var summary = new SecurityAuditSummary(
            [Result(CheckStatus.Ok, ModuleGroup.Privacy)],
            DateTimeOffset.Now,
            null);

        Assert.Equal(Enum.GetValues<ModuleGroup>().Length, summary.CategoryBreakdowns.Count);
        var privacy = summary.CategoryBreakdowns.Single(b => b.Group == ModuleGroup.Privacy);
        Assert.Equal(1, privacy.Total);
        Assert.False(privacy.HasFailures);
    }
}
