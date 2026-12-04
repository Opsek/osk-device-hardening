using System;
using System.Threading.Tasks;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using OpsekHardening.DesignSystem;
using OpsekHardening.Localization;

namespace OpsekHardening.Features.RestorePoints;

public sealed partial class RestorePointsPage : UserControl
{
    public RestorePointsPage(RestorePointsViewModel viewModel)
    {
        ViewModel = viewModel;
        InitializeComponent();
    }

    public RestorePointsViewModel ViewModel { get; }

    /// <summary>Reload inventory whenever the shell navigates to this tab.</summary>
    public Task RefreshOnShowAsync() => ViewModel.LoadCommand.ExecuteAsync(null);

    public string LastSavedKicker { get; } = Loc.T("restore.lastSaved").ToUpperInvariant();
    public string CountKicker { get; } = Loc.T("restore.count").ToUpperInvariant();
    public string CreateLabel { get; } = Loc.T("restore.createPoint");
    public string CreateHint { get; } = Loc.T("restore.createHint");
    public string LoadLabel { get; } = Loc.T("restore.refresh");
    public string LoadHint { get; } = Loc.T("restore.refreshHint");
    public string CurrentStateLabel { get; } = Loc.T("restore.currentState");
    public string EmptyLabel { get; } = Loc.T("restore.emptyGuidance");
    public string WizardNote { get; } = Loc.T("restore.wizardNote");
    public string OpenWizardLabel { get; } = Loc.T("restore.openWizard");
    public string InfoTitle { get; } = Loc.T("restore.info.title");
    public string ProtectionOffNote { get; } = Loc.T("restore.protectionOffNote");
    public string EnableProtectionLabel { get; } = Loc.T("restore.enableProtection");
    public string RestoreConfirmTitle { get; } = Loc.T("restore.confirmTitle");
    public string RestoreConfirmBody { get; } = Loc.T("restore.confirmBody");
    public string RestoreConfirmAction { get; } = Loc.T("restore.confirmAction");

    public bool Not(bool value) => !value;

    // Visibility helper returns Visibility directly: a bool returning function
    // bound to a Visibility property trips an x:Bind code generation bug.
    public Visibility VisibleWhenFalse(bool value) => value ? Visibility.Collapsed : Visibility.Visible;

    public string CreateButtonLabel(bool creating) =>
        creating ? Loc.T("restore.creating") : CreateLabel;

    public Brush StatusBg(bool isError) =>
        ThemeBrushes.Get(this, isError ? "OpsekDangerWash10Brush" : "OpsekSuccessWash10Brush");

    public Brush StatusFg(bool isError) =>
        ThemeBrushes.Get(this, isError ? "OpsekDangerBrush" : "OpsekSuccessBrush");

    public string StatusGlyph(bool isError) => isError ? "\uE7BA" : "\uE73E";
    /// <summary>The "?" explainer dialog for restore points.</summary>
    private async void OnInfoClicked(object sender, RoutedEventArgs e)
    {
        var dialog = new ContentDialog
        {
            XamlRoot = XamlRoot,
            // Dialogs live in the popup layer, outside the themed RootGrid:
            // without this they follow the Windows theme, not the app theme.
            RequestedTheme = ActualTheme,
            Title = InfoTitle,
            Content = new TextBlock
            {
                Text = Loc.T("restore.info.body"),
                TextWrapping = TextWrapping.Wrap,
            },
            CloseButtonText = Loc.T("common.close"),
            DefaultButton = ContentDialogButton.Close,
        };
        await dialog.ShowAsync();
    }

    private async void OnRestoreClicked(object sender, RoutedEventArgs e)
    {
        if (sender is not Button button)
        {
            return;
        }

        int sequenceNumber;
        try
        {
            sequenceNumber = Convert.ToInt32(button.Tag);
        }
        catch
        {
            return;
        }

        var dialog = new ContentDialog
        {
            XamlRoot = XamlRoot,
            // Dialogs live in the popup layer, outside the themed RootGrid:
            // without this they follow the Windows theme, not the app theme.
            RequestedTheme = ActualTheme,
            Title = RestoreConfirmTitle,
            Content = new TextBlock
            {
                Text = RestoreConfirmBody,
                TextWrapping = TextWrapping.Wrap,
            },
            PrimaryButtonText = RestoreConfirmAction,
            CloseButtonText = Loc.T("common.cancel"),
            DefaultButton = ContentDialogButton.Close,
        };

        if (await dialog.ShowAsync() == ContentDialogResult.Primary)
        {
            await ViewModel.RestoreConfirmedAsync(sequenceNumber);
        }
    }
}
