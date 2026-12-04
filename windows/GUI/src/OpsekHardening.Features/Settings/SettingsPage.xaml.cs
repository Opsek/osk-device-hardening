using System;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using OpsekHardening.DesignSystem;
using OpsekHardening.Localization;

namespace OpsekHardening.Features.Settings;

/// <summary>
/// Settings: one page of cards (General, Behavior, Updates, About links)
/// closed by the We protect banner.
/// </summary>
public sealed partial class SettingsPage : UserControl
{
    private bool _comboReady;

    public SettingsPage(SettingsViewModel viewModel)
    {
        ViewModel = viewModel;
        InitializeComponent();

        // Bind SelectedIndex only after ItemsSource is set. Assigning ItemsSource
        // after a TwoWay SelectedIndex binding resets the index to -1/0 and can
        // overwrite the saved language with System before the user touches it.
        LanguageBox.ItemsSource = new[]
        {
            Loc.T("settings.language.system"),
            Loc.T("settings.language.english"),
            Loc.T("settings.language.french"),
            Loc.T("settings.language.spanish"),
            Loc.T("settings.language.portuguese"),
            Loc.T("settings.language.german"),
        };
        ThemeBox.ItemsSource = new[]
        {
            Loc.T("settings.theme.system"),
            Loc.T("settings.theme.light"),
            Loc.T("settings.theme.dark"),
        };
        RestorePolicyBox.ItemsSource = new[]
        {
            Loc.T("settings.restorePolicy.ask"),
            Loc.T("settings.restorePolicy.always"),
            Loc.T("settings.restorePolicy.never"),
        };

        LanguageBox.SelectedIndex = ViewModel.LanguageIndex;
        ThemeBox.SelectedIndex = ViewModel.ThemeIndex;
        RestorePolicyBox.SelectedIndex = ViewModel.RestorePolicyIndex;
        _comboReady = true;
    }

    public SettingsViewModel ViewModel { get; }

    public string GeneralKicker { get; } = Loc.T("settings.tab.general").ToUpperInvariant();
    public string BehaviorKicker { get; } = Loc.T("settings.tab.behavior").ToUpperInvariant();
    public string UpdatesKicker { get; } = Loc.T("settings.updates").ToUpperInvariant();
    public string AboutKicker { get; } = Loc.T("settings.about").ToUpperInvariant();
    public string LanguageLabel { get; } = Loc.T("settings.language");
    public string ThemeLabel { get; } = Loc.T("settings.theme");
    public string RestartNote { get; } = Loc.T("settings.restartNote");
    public string RestorePolicyLabel { get; } = Loc.T("settings.restorePolicy");
    public string ConfirmStrictLabel { get; } = Loc.T("settings.confirmStrict");
    public string CheckUpdatesLabel { get; } = Loc.T("settings.checkUpdates");
    public string AuditsLabel { get; } = Loc.T("settings.link.audits");
    public string PrivacyLabel { get; } = Loc.T("settings.link.privacy");
    public string WeProtectTitle { get; } = Loc.T("settings.weProtect.title");
    public string WeProtectBody { get; } = Loc.T("settings.weProtect.body");
    public string PersistErrorTitle { get; } = Loc.T("settings.persistError.title");

    public string ProductLine { get; } = "Windows hardening";

    public string VersionLine => $"{Loc.T("common.version")} {ViewModel.InstalledVersion}";

    public bool Not(bool value) => !value;

    public string CheckLabel(bool checking) =>
        checking ? Loc.T("settings.checking") : Loc.T("settings.checkUpdates");

    public string DownloadLabel(bool downloading) =>
        downloading ? Loc.T("settings.verifying") : Loc.T("settings.downloadVerify");

    /// <summary>Download line tint: success green when verified, danger red when
    /// verification failed, else secondary (release cannot be verified).</summary>
    public Brush DownloadBrush(bool succeeded, bool blocked)
    {
        var key = succeeded ? "OpsekSuccessBrush" : blocked ? "OpsekDangerBrush" : "OpsekTextSecondaryBrush";
        return ThemeBrushes.Get(this, key);
    }

    /// <summary>Result line tint: success green, danger red, else primary.</summary>
    public Brush ResultBrush(bool upToDate, bool failed)
    {
        var key = upToDate ? "OpsekSuccessBrush" : failed ? "OpsekDangerBrush" : "OpsekTextPrimaryBrush";
        return ThemeBrushes.Get(this, key);
    }

    private void OnLanguageSelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (!_comboReady || LanguageBox.SelectedIndex < 0)
        {
            return;
        }

        ViewModel.LanguageIndex = LanguageBox.SelectedIndex;
    }

    private void OnThemeSelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (!_comboReady || ThemeBox.SelectedIndex < 0)
        {
            return;
        }

        ViewModel.ThemeIndex = ThemeBox.SelectedIndex;
    }

    private void OnRestorePolicySelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (!_comboReady || RestorePolicyBox.SelectedIndex < 0)
        {
            return;
        }

        ViewModel.RestorePolicyIndex = RestorePolicyBox.SelectedIndex;
    }

    private async void OnOpsekLinkClicked(object sender, RoutedEventArgs e) =>
        await Windows.System.Launcher.LaunchUriAsync(new Uri("https://www.opsek.io"));

    private async void OnAuditsClicked(object sender, RoutedEventArgs e) =>
        await Windows.System.Launcher.LaunchUriAsync(new Uri("https://github.com/Opsek/opsek-hardening/tree/main/audits"));

    private async void OnPrivacyClicked(object sender, RoutedEventArgs e) =>
        await Windows.System.Launcher.LaunchUriAsync(new Uri("https://www.opsek.io/"));

    private async void OnGitHubClicked(object sender, RoutedEventArgs e) =>
        await Windows.System.Launcher.LaunchUriAsync(new Uri("https://github.com/Opsek/opsek-hardening"));
}
