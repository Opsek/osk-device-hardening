using OpsekHardening.Domain.Entities;
using Xunit;

namespace OpsekHardening.Domain.Tests;

public class CredentialGuardTests
{
    [Theory]
    [InlineData("Enterprise", true)]
    [InlineData("EnterpriseS", true)]
    [InlineData("Education", true)]
    [InlineData("IoTEnterprise", true)]
    [InlineData("ServerRdsh", true)]
    [InlineData("ServerStandard", true)]
    [InlineData("ServerDatacenter", true)]
    [InlineData("Professional", false)]
    [InlineData("ProfessionalEducation", false)]
    [InlineData("Core", false)]
    [InlineData("", false)]
    [InlineData(null, false)]
    [InlineData("   ", false)]
    public void IsEnterpriseOrEducation_MatchesCredentialGuardSupport(string editionId, bool expected)
    {
        Assert.Equal(expected, WindowsEdition.IsEnterpriseOrEducation(editionId));
    }

    [Fact]
    public void OnlyCredentialGuard_IsEnterpriseOnly()
    {
        var enterpriseOnly = ModuleCatalog.All.Where(m => m.EnterpriseOnly).Select(m => m.Id).ToArray();
        Assert.Equal(new[] { "CredentialGuard" }, enterpriseOnly);
    }
}
