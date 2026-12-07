using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.Entities;
using OpsekHardening.Domain.UseCases;
using OpsekHardening.Localization;

namespace OpsekHardening.Features.Settings;

/// <summary>
/// Single page settings: general preferences, hardening behavior and the
/// on demand update check. Every change persists immediately.
/// </summary>
public sealed partial class SettingsViewModel : ObservableObject
{
    private readonly ISettingsStore _store;
    private readonly CheckForUpdatesUseCase _checkForUpdates;
    private readonly DownloadVerifiedUpdateUseCase? _downloadUpdate;
    private ReleaseInstaller? _installer;
    private bool _initializing = true;

    public SettingsViewModel(
        ISettingsStore store,
        CheckForUpdatesUseCase checkForUpdates,
        string installedVersion,
        DownloadVerifiedUpdateUseCase? downloadUpdate = null)
    {
        _store = store;
        _checkForUpdates = checkForUpdates;
        _downloadUpdate = downloadUpdate;
        InstalledVersion = installedVersion;

        var settings = store.Load();
        ThemeIndex = (int)settings.Theme;
        LanguageIndex = (int)settings.Language;
        RestorePolicyIndex = (int)settings.RestorePoints;
        ConfirmStrict = settings.ConfirmStrict;
        _initializing = false;
    }

    /// <summary>Raised when the user picks a theme, so the shell can apply it at once.</summary>
    public event Action<AppTheme>? ThemeChanged;

    /// <summary>Raised when the user picks a language that differs from the active one.</summary>
    public event Action<AppLanguage>? LanguageChanged;

    public string InstalledVersion { get; }

    /// <summary>Set when a settings save failed. The page shows it as a danger banner.</summary>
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

    /// <summary>Set when a newer release exists. The row then offers Download and verify.</summary>
    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasReleaseUrl))]
    private Uri? _releaseUrl;

    [ObservableProperty]
    private bool _isDownloading;

    /// <summary>Outcome of Download and verify: the saved path, or why nothing was saved.</summary>
    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasDownloadStatus))]
    private string? _downloadStatusLabel;

    [ObservableProperty]
    private bool _downloadSucceeded;

    /// <summary>True when the app blocked the release because it is unsigned or tampered. The line then shows in the danger color.</summary>
    [ObservableProperty]
    private bool _downloadBlocked;

    /// <summary>True when the last check found the installed version current.</summary>
    [ObservableProperty]
    private bool _isUpToDate;

    /// <summary>True when the last check failed. The row then shows in the danger color.</summary>
    [ObservableProperty]
    private bool _updateCheckFailed;

    public bool HasUpdateResult => UpdateResultLabel is not null;

    public bool HasReleaseUrl => ReleaseUrl is not null;

    public bool HasDownloadStatus => DownloadStatusLabel is not null;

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
        _installer = null;
        ClearDownloadStatus();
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
                _installer = result.Installer;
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

    /// <summary>
    /// Downloads the installer and keeps it only once it matches the release's
    /// signed checksums, then shows the verified file in Explorer. The feed's
    /// URL is never handed to the OS.
    /// </summary>
    [RelayCommand]
    private async Task DownloadVerifiedAsync()
    {
        if (IsDownloading)
        {
            return;
        }

        IsDownloading = true;
        ClearDownloadStatus();
        try
        {
            if (_downloadUpdate is null)
            {
                throw new UpdateDownloadException(UpdateDownloadFailure.VerificationNotConfigured);
            }

            // A release without an installer for this machine cannot be verified either.
            if (_installer is null)
            {
                throw new UpdateDownloadException(UpdateDownloadFailure.UnsignedRelease);
            }

            var path = await _downloadUpdate.ExecuteAsync(_installer);
            DownloadStatusLabel = string.Format(Loc.T("settings.verifiedSaved"), path);
            DownloadSucceeded = true;
            RevealInExplorer(path);
        }
        catch (UpdateDownloadException ex)
        {
            DownloadStatusLabel = DownloadFailureMessage(ex);
            DownloadBlocked = ex.IsTamperSignal;
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"Update download failed: {ex}");
            DownloadStatusLabel = string.Format(Loc.T("settings.downloadFailed"), ex.Message);
        }
        finally
        {
            IsDownloading = false;
        }
    }

    internal static string DownloadFailureMessage(UpdateDownloadException ex) => ex.Failure switch
    {
        UpdateDownloadFailure.VerificationNotConfigured => Loc.T("settings.notConfigured"),
        UpdateDownloadFailure.UnsignedRelease => Loc.T("settings.unsigned"),
        UpdateDownloadFailure.BadSignature => Loc.T("settings.badSignature"),
        UpdateDownloadFailure.AssetNotListed => Loc.T("settings.assetNotListed"),
        UpdateDownloadFailure.ChecksumMismatch => Loc.T("settings.checksumMismatch"),
        _ => string.Format(Loc.T("settings.downloadFailed"), ex.Detail ?? ex.Failure.ToString()),
    };

    private void ClearDownloadStatus()
    {
        DownloadStatusLabel = null;
        DownloadSucceeded = false;
        DownloadBlocked = false;
    }

    private static void RevealInExplorer(string path)
    {
        try
        {
            System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo
            {
                FileName = "explorer.exe",
                Arguments = $"/select,\"{path}\"",
                UseShellExecute = true,
            });
        }
        catch (Exception ex) when (ex is System.ComponentModel.Win32Exception or InvalidOperationException)
        {
            System.Diagnostics.Debug.WriteLine($"Could not reveal {path}: {ex.Message}");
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
            // Update only the keys this page owns. The Modules "don't ask again"
            // flow can change RestorePoints after this view model was created.
            // Writing it from the index read at construction would revert that
            // choice without notice, so it is not saved here.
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
