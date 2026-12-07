using OpsekHardening.Localization;
using Xunit;

namespace OpsekHardening.Domain.Tests;

public class CountStringLocalizationTests
{
    public static TheoryData<string> Languages => new() { "English", "French", "Spanish", "Portuguese", "German" };

    private static IReadOnlyDictionary<string, string> Table(string language) => language switch
    {
        "English" => StringTables.English,
        "French" => StringTables.French,
        "Spanish" => StringTables.Spanish,
        "Portuguese" => StringTables.Portuguese,
        _ => StringTables.German,
    };

    // A run of one module uses the singular strings. They name the count
    // themselves, like dashboard.fixOneFinding.
    [Theory]
    [MemberData(nameof(Languages))]
    public void SingularStrings_NameOneModule(string language)
    {
        var table = Table(language);
        foreach (var key in new[] { "modules.confirmCustomOne", "modules.appliesSummaryOne", "modules.result.previewBodyOne" })
        {
            Assert.Contains("1", table[key]);
            Assert.DoesNotContain("{0}", table[key]);
        }
    }

    // Both result templates take the controls changed and the controls in the run.
    [Theory]
    [MemberData(nameof(Languages))]
    public void ResultTemplates_FormatInEveryTable(string language)
    {
        var table = Table(language);
        Assert.Equal(
            table["modules.result.appliedBodyOne"].Replace("{0}", "1").Replace("{1}", "1"),
            string.Format(table["modules.result.appliedBodyOne"], 1, 1));
        Assert.Contains("3", string.Format(table["modules.result.appliedBody"], 2, 3));
    }

    // French agrees with the first number, so the noun follows the total:
    // "1 sur 3 contrôles corrigés", not "1 contrôles corrigés sur 3".
    [Fact]
    public void FrenchResult_PutsTheNounAfterTheTotal()
    {
        Assert.Equal("1 sur 3 contrôles corrigés.", string.Format(StringTables.French["modules.result.appliedBody"], 1, 3));
        Assert.Equal("1 sur 1 contrôle corrigé.", string.Format(StringTables.French["modules.result.appliedBodyOne"], 1, 1));
    }
}
