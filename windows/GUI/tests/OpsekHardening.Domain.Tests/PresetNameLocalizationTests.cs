using OpsekHardening.Localization;
using Xunit;

namespace OpsekHardening.Domain.Tests;

public class PresetNameLocalizationTests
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

    // Apply preset names feed modules.completion. They must be localized in
    // every table, so the completion message never mixes in English. Paranoid
    // Mode reuses the dashboard button label, so the message names the
    // preset the user just clicked.
    [Theory]
    [InlineData("modules.presetRecommended")]
    [InlineData("modules.presetStrict")]
    [InlineData("modules.presetCustom")]
    [InlineData("dashboard.paranoid")]
    public void PresetNameKeys_AreDefinedInEveryTable(string key)
    {
        Assert.True(StringTables.English.ContainsKey(key), $"English missing {key}");
        Assert.True(StringTables.French.ContainsKey(key), $"French missing {key}");
        Assert.True(StringTables.Spanish.ContainsKey(key), $"Spanish missing {key}");
        Assert.True(StringTables.Portuguese.ContainsKey(key), $"Portuguese missing {key}");
        Assert.True(StringTables.German.ContainsKey(key), $"German missing {key}");
    }

    // Both completion templates take the same four arguments: preset name,
    // controls changed, controls in the run, time.
    [Theory]
    [MemberData(nameof(Languages))]
    public void CompletionTemplates_FormatInEveryTable(string language)
    {
        var table = Table(language);
        foreach (var key in new[] { "modules.completion", "modules.completionOne" })
        {
            var message = string.Format(table[key], "PRESET", 1, 1, "12:34");
            Assert.Contains("PRESET", message);
            Assert.Contains("12:34", message);
        }
    }
}
