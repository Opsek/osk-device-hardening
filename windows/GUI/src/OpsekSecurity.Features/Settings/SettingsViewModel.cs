using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using OpsekSecurity.Domain.Abstractions;
using OpsekSecurity.Domain.Entities;
using OpsekSecurity.Domain.UseCases;
using OpsekSecurity.Localization;

namespace OpsekSecurity.Features.Settings;

/// <summary>
/// Single page settings: general preferences, hardening behavior and the
/// on demand update check. Every change persists immediately.
/// </summary>
public sealed partial class SettingsViewModel : ObservableObject
{
    private readonly ISettingsStore _store;
    private readonly CheckForUpdatesUseCase _checkForUpdates;
    private bool _initializing = true;

    public SettingsViewModel(
        ISettingsStore store,
        CheckForUpdatesUseCase checkForUpdates,
        string installedVersion)
    {
        _store = store;
        _checkForUpdates = checkForUpdates;
        InstalledVersion = installedVersion;

        var settings = store.Load();
        ThemeIndex = (int)settings.Theme;
        LanguageIndex = (int)settings.Language;
        RestorePolicyIndex = (int)settings.RestorePoints;
        ConfirmStrict = settings.ConfirmStrict;
        _initializing = false;
    }

    /// <summary>Raised when the user picks a theme, so the shell can re-skin live.</summary>
    public event Action<AppTheme>? ThemeChanged;

    /// <summary>Raised when the user picks a language that differs from the active one.</summary>
    public event Action<AppLanguage>? LanguageChanged;

    public string InstalledVersion { get; }

    /// <summary>Set when a settings save failed; shown as a danger banner.</summary>
    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasPersistError))]
    private string? _lastPersistError;

    public bool HasPersistError => LastPersistError is not null;

    [ObservableProperty]
    private int _themeIndex;

    [ObservableProperty]
    private int _languageIndex;

    [ObservableProperty]
    private int _restorePolicyIndex;

    [ObservableProperty]
    private bool _confirmStrict;

    [ObservableProperty]
    private bool _isCheckingUpdates;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasUpdateResult))]
    private string? _updateResultLabel;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasReleaseUrl))]
    private Uri? _releaseUrl;

    /// <summary>True when the last check found the installed version current.</summary>
    [ObservableProperty]
    private bool _isUpToDate;

    /// <summary>True when the last check errored; styles the row as danger.</summary>
    [ObservableProperty]
    private bool _updateCheckFailed;

    public bool HasUpdateResult => UpdateResultLabel is not null;

    public bool HasReleaseUrl => ReleaseUrl is not null;

    [RelayCommand]
    private async Task OpenReleaseAsync()
    {
        if (ReleaseUrl is not null)
        {
            await Windows.System.Launcher.LaunchUriAsync(ReleaseUrl);
        }
    }

    partial void OnThemeIndexChanged(int value)
    {
        Persist();
        if (!_initializing)
        {
            ThemeChanged?.Invoke((AppTheme)value);
        }
    }

    partial void OnLanguageIndexChanged(int value)
    {
        Persist();
        var languageCount = Enum.GetValues<AppLanguage>().Length;
        if (_initializing || value < 0 || value >= languageCount)
        {
            return;
        }

        var language = (AppLanguage)value;
        if (language == Loc.ConfiguredLanguage)
        {
            return;
        }

        LanguageChanged?.Invoke(language);
    }

    partial void OnRestorePolicyIndexChanged(int value)
    {
        if (_initializing || value < 0 || value >= Enum.GetValues<RestorePointPolicy>().Length)
        {
            return;
        }

        try
        {
            _store.Update(s => s.RestorePoints = (RestorePointPolicy)value);
            LastPersistError = null;
        }
        catch (Exception ex)
        {
            LastPersistError = ex.Message;
        }
    }

    partial void OnConfirmStrictChanged(bool value) => Persist();

    [RelayCommand]
    private async Task CheckUpdatesAsync()
    {
        if (IsCheckingUpdates)
        {
            return;
        }

        IsCheckingUpdates = true;
        UpdateResultLabel = null;
        ReleaseUrl = null;
        IsUpToDate = false;
        UpdateCheckFailed = false;
        try
        {
            var result = await _checkForUpdates.ExecuteAsync();
            if (result.NoReleasePublished)
            {
                UpdateResultLabel = string.Format(Loc.T("settings.noRelease"), InstalledVersion);
                IsUpToDate = true;
            }
            else if (result.UpdateAvailable)
            {
                UpdateResultLabel = $"{Loc.T("settings.updateAvailable")} {result.LatestVersion}";
                ReleaseUrl = result.ReleaseUrl;
            }
            else
            {
                UpdateResultLabel = string.Format(
                    Loc.T("settings.updateCurrent"),
                    result.LatestVersion ?? InstalledVersion);
                IsUpToDate = true;
            }
        }
        catch (Exception ex)
        {
            // Network and HTTP errors are not useful to the user as raw text,
            // but keep them for debugging.
            System.Diagnostics.Debug.WriteLine($"Update check failed: {ex}");
            UpdateResultLabel = Loc.T("settings.updateFailed");
            UpdateCheckFailed = true;
        }
        finally
        {
            IsCheckingUpdates = false;
        }
    }

    private void Persist()
    {
        if (_initializing)
        {
            return;
        }

        try
        {
            // Update only the keys this page owns. RestorePoints may have been
            // changed by the Modules "don't ask again" flow since this view model
            // was created; writing it from the index captured at construction
            // would silently revert that choice, so it is not persisted here.
            _store.Update(s =>
            {
                s.Theme = (AppTheme)ThemeIndex;
                s.Language = (AppLanguage)LanguageIndex;
                s.ConfirmStrict = ConfirmStrict;
            });
            LastPersistError = null;
        }
        catch (Exception ex)
        {
            LastPersistError = ex.Message;
        }
    }
}
