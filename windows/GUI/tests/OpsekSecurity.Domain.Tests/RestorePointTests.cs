using OpsekSecurity.Domain.Entities;
using Xunit;

namespace OpsekSecurity.Domain.Tests;

public class RestorePointTests
{
    [Fact]
    public void BeforeHardeningTag_FollowsTheDescription()
    {
        var before = new RestorePoint(1, RestorePoint.BeforeHardeningDescription, DateTimeOffset.Now, RestorePointKind.ModifySettings);
        var manual = new RestorePoint(2, RestorePoint.ManualDescription, DateTimeOffset.Now, RestorePointKind.ModifySettings);

        Assert.True(before.IsBeforeHardeningPoint);
        Assert.False(manual.IsBeforeHardeningPoint);
        Assert.True(manual.IsOpsekPoint);
    }

    [Fact]
    public void BeforeHardeningTag_IgnoresSurroundingWhitespace()
    {
        var padded = new RestorePoint(1, "  " + RestorePoint.BeforeHardeningDescription + " ", DateTimeOffset.Now, RestorePointKind.ModifySettings);

        Assert.True(padded.IsOpsekPoint);
        Assert.True(padded.IsBeforeHardeningPoint);
    }

    [Theory]
    [InlineData("Opsektweak restore", false)]
    [InlineData("Windows Update", false)]
    [InlineData("", false)]
    [InlineData("Opsek Security manual point", true)]
    [InlineData("opsek security before hardening", true)]
    public void AppPoint_NeedsTheFullProductName(string description, bool expected)
    {
        var point = new RestorePoint(1, description, DateTimeOffset.Now, RestorePointKind.ModifySettings);

        Assert.Equal(expected, point.IsOpsekPoint);
    }
}
