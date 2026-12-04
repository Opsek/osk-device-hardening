using OpsekHardening.Domain.Entities;
using OpsekHardening.Localization;
using Xunit;

namespace OpsekHardening.Domain.Tests;

public class MicrosoftSupportLinksTests
{
    [Theory]
    [InlineData(AppLanguage.English, "en-us")]
    [InlineData(AppLanguage.French, "fr-fr")]
    [InlineData(AppLanguage.Spanish, "es-es")]
    [InlineData(AppLanguage.Portuguese, "pt-pt")]
    [InlineData(AppLanguage.German, "de-de")]
    public void BitLockerOverview_UsesActiveUiLanguage(AppLanguage language, string locale)
    {
        Loc.Configure(language);
        var url = MicrosoftSupportLinks.BitLockerOverview();
        Assert.StartsWith($"https://support.microsoft.com/{locale}/windows/bitlocker-overview-", url);
        Assert.Contains(MicrosoftSupportLinks.BitLockerOverviewArticleId, url);
    }

    [Fact]
    public void SupportLocale_SystemFallsBackThroughLoc()
    {
        Loc.Configure(AppLanguage.System);
        var locale = MicrosoftSupportLinks.SupportLocale();
        Assert.Contains(locale, new[] { "en-us", "fr-fr", "es-es", "pt-pt", "de-de" });
    }
}
