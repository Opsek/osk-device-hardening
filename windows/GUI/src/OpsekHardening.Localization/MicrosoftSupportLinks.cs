using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Localization;

/// <summary>
/// Builds Microsoft Support URLs in the active UI language.
/// Article GUIDs are stable, and the locale prefix selects the translated page.
/// </summary>
public static class MicrosoftSupportLinks
{
    /// <summary>
    /// BitLocker overview covering Device Encryption (Home) and BitLocker Drive Encryption (Pro).
    /// </summary>
    public const string BitLockerOverviewArticleId = "44c0c61c-989d-4a69-8822-b95cd49b1bbf";

    public const string BitLockerOverviewSlug = "bitlocker-overview";

    public static string BitLockerOverview() =>
        Article(BitLockerOverviewSlug, BitLockerOverviewArticleId);

    public static string Article(string englishSlug, string articleId) =>
        $"https://support.microsoft.com/{SupportLocale()}/windows/{englishSlug}-{articleId}";

    public static string SupportLocale(AppLanguage? language = null)
    {
        var effective = language ?? Loc.EffectiveLanguage;
        return effective switch
        {
            AppLanguage.French => "fr-fr",
            AppLanguage.Spanish => "es-es",
            AppLanguage.Portuguese => "pt-pt",
            AppLanguage.German => "de-de",
            _ => "en-us",
        };
    }
}
