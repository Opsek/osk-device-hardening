using System.Globalization;
using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Localization;

/// <summary>
/// String lookup for the UI. English is the reference table; other
/// languages fall back to English for any missing key. The language is
/// configured at startup. Changing it in Settings persists immediately and
/// the shell offers a restart so every screen reloads strings.
/// </summary>
public static class Loc
{
    private static IReadOnlyDictionary<string, string> _active = StringTables.English;

    public static AppLanguage ConfiguredLanguage { get; private set; } = AppLanguage.System;

    /// <summary>Resolved language after System is expanded.</summary>
    public static AppLanguage EffectiveLanguage { get; private set; } = AppLanguage.English;

    /// <summary>Culture used for dates and number formatting.</summary>
    public static CultureInfo Culture { get; private set; } = CultureInfo.GetCultureInfo("en-US");

    public static void Configure(AppLanguage language)
    {
        ConfiguredLanguage = language;
        EffectiveLanguage = language == AppLanguage.System
            ? FromSystem()
            : language;

        _active = TableFor(EffectiveLanguage);
        Culture = CultureFor(EffectiveLanguage);
    }

    /// <summary>Returns the localized string, falling back to English, then to the key itself.</summary>
    public static string T(string key)
    {
        if (_active.TryGetValue(key, out var value))
        {
            return value;
        }

        return StringTables.English.TryGetValue(key, out var english) ? english : key;
    }

    /// <summary>Returns the string of the active language, or <paramref name="fallback"/>
    /// when that language has no entry. For text whose English lives outside the tables.</summary>
    public static string TOr(string key, string fallback) =>
        _active.TryGetValue(key, out var value) ? value : fallback;

    private static AppLanguage FromSystem()
    {
        var two = CultureInfo.CurrentUICulture.TwoLetterISOLanguageName;
        return two switch
        {
            "fr" => AppLanguage.French,
            "es" => AppLanguage.Spanish,
            "pt" => AppLanguage.Portuguese,
            "de" => AppLanguage.German,
            _ => AppLanguage.English,
        };
    }

    private static IReadOnlyDictionary<string, string> TableFor(AppLanguage language) => language switch
    {
        AppLanguage.French => StringTables.French,
        AppLanguage.Spanish => StringTables.Spanish,
        AppLanguage.Portuguese => StringTables.Portuguese,
        AppLanguage.German => StringTables.German,
        _ => StringTables.English,
    };

    private static CultureInfo CultureFor(AppLanguage language) => language switch
    {
        AppLanguage.French => CultureInfo.GetCultureInfo("fr-FR"),
        AppLanguage.Spanish => CultureInfo.GetCultureInfo("es-ES"),
        AppLanguage.Portuguese => CultureInfo.GetCultureInfo("pt-PT"),
        AppLanguage.German => CultureInfo.GetCultureInfo("de-DE"),
        _ => CultureInfo.GetCultureInfo("en-US"),
    };
}
