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

/// <summary>How the app handles the restore point safety net before an apply run.</summary>
public enum RestorePointPolicy
{
    /// <summary>Ask on every apply (default).</summary>
    Ask,

    /// <summary>Always create one without asking.</summary>
    Always,

    /// <summary>Never create one. The confirmation dialog states this plainly.</summary>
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
/// Settable view of AppSettings used only inside ISettingsStore.Update so a
/// caller changes one key while the store re-reads and re-saves the rest.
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
