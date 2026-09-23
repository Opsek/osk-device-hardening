using OpsekSecurity.Data.Updates;
using Xunit;

namespace OpsekSecurity.Data.Tests;

public class GitHubUpdateServiceTests
{
    [Theory]
    [InlineData("v1.1.0", "1.0.0", true)]
    [InlineData("1.1.0", "1.0.0", true)]
    [InlineData("v1.0.0", "1.0.0", false)]
    [InlineData("v0.9.0", "1.0.0", false)]
    [InlineData("v2", "1.0.0", true)]
    public void IsNewer_ComparesSemanticVersions(string latest, string installed, bool expected)
    {
        Assert.Equal(expected, GitHubUpdateService.IsNewer(latest, installed));
    }

    [Fact]
    public void IsNewer_UnparseableTag_FallsBackToInequality()
    {
        Assert.True(GitHubUpdateService.IsNewer("2026-07-release", "1.0.0"));
        Assert.False(GitHubUpdateService.IsNewer("", "1.0.0"));
        Assert.False(GitHubUpdateService.IsNewer("v1.0.0", "V1.0.0"));
    }
}
