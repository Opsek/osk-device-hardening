namespace OpsekHardening.Domain.Entities;

public enum AppTheme
{
    System,
    Light,
    Dark,
}

public enum AppLanguage
{
    System,
    English,
    French,
    Spanish,
    Portuguese,
    German,
}

/// <summary>Whether the app creates a System Restore point before an apply run.</summary>
public enum RestorePointPolicy
{
    /// <summary>Ask before every apply. The default.</summary>
    Ask,

    Always,

    /// <summary>Never create one. The confirmation dialog tells the user so.</summary>
    Never,
}

/// <summary>
/// User preferences persisted under %APPDATA%\Opsek Hardening\settings.json.
/// </summary>
public sealed record AppSettings
{
    public AppTheme Theme { get; init; } = AppTheme.System;
    public AppLanguage Language { get; init; } = AppLanguage.System;
    public RestorePointPolicy RestorePoints { get; init; } = RestorePointPolicy.Ask;

    /// <summary>Extra confirmation before applying the Strict preset.</summary>
    public bool ConfirmStrict { get; init; } = true;

    public static AppSettings Defaults { get; } = new();
}

/// <summary>
/// Settable copy of AppSettings, used only inside ISettingsStore.Update. A
/// caller changes the keys it owns, and the store re-reads and saves the rest.
/// </summary>
public sealed class MutableAppSettings
{
    public AppTheme Theme { get; set; }
    public AppLanguage Language { get; set; }
    public RestorePointPolicy RestorePoints { get; set; }
    public bool ConfirmStrict { get; set; }

    public static MutableAppSettings From(AppSettings s) => new()
    {
        Theme = s.Theme,
        Language = s.Language,
        RestorePoints = s.RestorePoints,
        ConfirmStrict = s.ConfirmStrict,
    };

    public AppSettings ToAppSettings() => new()
    {
        Theme = Theme,
        Language = Language,
        RestorePoints = RestorePoints,
        ConfirmStrict = ConfirmStrict,
    };
}
