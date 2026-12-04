using OpsekHardening.Domain.Entities;
using OpsekHardening.Localization;
using Xunit;

namespace OpsekHardening.Domain.Tests;

public class ModuleTranslationTests
{
    public static TheoryData<string> Languages => new() { "French", "Spanish", "Portuguese", "German" };

    private static IReadOnlyDictionary<string, string> Table(string language) => language switch
    {
        "French" => StringTables.French,
        "Spanish" => StringTables.Spanish,
        "Portuguese" => StringTables.Portuguese,
        _ => StringTables.German,
    };

    [Theory]
    [MemberData(nameof(Languages))]
    public void EveryModule_HasTitleSummaryAndNote(string language)
    {
        var table = Table(language);
        foreach (var module in ModuleCatalog.All)
        {
            Assert.True(table.ContainsKey($"module.{module.Id}.title"), $"{language}: module.{module.Id}.title");
            Assert.True(table.ContainsKey($"module.{module.Id}.summary"), $"{language}: module.{module.Id}.summary");
            if (module.EditionNote is not null)
            {
                Assert.True(table.ContainsKey($"module.{module.Id}.note"), $"{language}: module.{module.Id}.note");
            }
        }
    }

    [Theory]
    [MemberData(nameof(Languages))]
    public void EveryEnglishKey_IsTranslated(string language)
    {
        var table = Table(language);
        var missing = StringTables.English.Keys.Where(k => !table.ContainsKey(k)).ToList();
        Assert.Empty(missing);
    }
}
