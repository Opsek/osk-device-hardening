using OpsekHardening.Domain.Entities;
using Xunit;

namespace OpsekHardening.Domain.Tests;

public class ModuleCatalogTests
{
    [Fact]
    public void Catalog_HasTwentyTwoModules()
    {
        Assert.Equal(22, ModuleCatalog.All.Count);
    }

    [Fact]
    public void Ids_AreUnique()
    {
        var ids = ModuleCatalog.All.Select(m => m.Id).ToList();
        Assert.Equal(ids.Count, ids.Distinct(StringComparer.OrdinalIgnoreCase).Count());
    }

    [Fact]
    public void ScriptNames_AreUnique()
    {
        var names = ModuleCatalog.All.Select(m => m.ScriptName).ToList();
        Assert.Equal(names.Count, names.Distinct(StringComparer.OrdinalIgnoreCase).Count());
    }

    [Fact]
    public void EveryGroup_HasAtLeastOneModule()
    {
        foreach (var group in Enum.GetValues<ModuleGroup>())
        {
            Assert.NotEmpty(ModuleCatalog.InGroup(group));
        }
    }

    [Fact]
    public void RecommendedSelection_IsStrictSubsetOfStrict()
    {
        var recommended = ModuleCatalog.RecommendedSelection.Select(m => m.Id).ToHashSet();
        var strict = ModuleCatalog.StrictSelection.Select(m => m.Id).ToHashSet();
        Assert.True(recommended.IsProperSubsetOf(strict));
        Assert.Equal(ModuleCatalog.All.Count, strict.Count);
    }

    [Fact]
    public void Lookups_AreCaseInsensitive()
    {
        Assert.NotNull(ModuleCatalog.ById("uac"));
        Assert.NotNull(ModuleCatalog.ByScriptName("windows firewall"));
        Assert.Null(ModuleCatalog.ById("nonexistent"));
    }

    [Fact]
    public void CheckOnlyModules_IncludeManualDiskEncryption()
    {
        var checkOnly = ModuleCatalog.All.Where(m => m.IsCheckOnly).Select(m => m.Id).OrderBy(x => x).ToList();
        Assert.Equal(new[] { "DiskEncryption", "OnlineAccounts", "SecureBoot" }, checkOnly);
        var disk = ModuleCatalog.ById("DiskEncryption");
        Assert.NotNull(disk);
        Assert.Equal(WindowsSettingsTargets.DiskEncryption, disk!.SettingsUri);
        Assert.True(disk.OffersMicrosoftDocs);
    }

    [Theory]
    [InlineData("Core", true)]
    [InlineData("CoreSingleLanguage", true)]
    [InlineData("Professional", false)]
    [InlineData("Enterprise", false)]
    public void WindowsEdition_IsHome_MatchesCorePrefix(string editionId, bool expected)
    {
        Assert.Equal(expected, WindowsEdition.IsHome(editionId));
    }
}
