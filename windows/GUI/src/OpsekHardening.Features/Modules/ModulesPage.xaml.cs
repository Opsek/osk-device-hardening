using System;
using System.Linq;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using OpsekHardening.DesignSystem;
using OpsekHardening.Domain.Entities;
using OpsekHardening.Features.Shared;
using OpsekHardening.Localization;

namespace OpsekHardening.Features.Modules;

/// <summary>
/// Modules screen. The apply flow runs through in window modals: the
/// typed Strict gate, the two step restore point and confirm steps
/// (with Preview), then the operation result.
/// </summary>
public sealed partial class ModulesPage : UserControl
{
    public ModulesPage(ModulesViewModel viewModel)
    {
        ViewModel = viewModel;
        InitializeComponent();
    }

    public ModulesViewModel ViewModel { get; }

    public string PresetRecommendedLabel { get; } = Loc.T("modules.presetRecommended");
    public string PresetStrictLabel { get; } = Loc.T("modules.presetStrict");
    public string PresetCustomLabel { get; } = Loc.T("modules.presetCustom");
    public string ApplyLabel { get; } = Loc.T("modules.apply");
    public string ClearLabel { get; } = Loc.T("modules.clear");
    public string SelectedKicker { get; } = Loc.T("modules.selectedKicker").ToUpperInvariant();

    public string RecommendedCount { get; } =
        ModuleCatalog.RecommendedSelection.Count(ModuleAvailability.CanApply).ToString();

    public string StrictCount { get; } =
        ModuleCatalog.StrictSelection.Count(ModuleAvailability.CanApply).ToString();

    // Modal copy
    public string GateTitle { get; } = Loc.T("modules.gate.title");
    public string GateBody { get; } = Loc.T("modules.gate.body");
    public string GatePlaceholder { get; } = string.Format(Loc.T("modules.gate.placeholder"), ModulesViewModel.StrictGateWord);
    public string GateConfirmLabel { get; } = Loc.T("modules.gate.confirm");
    public string RestoreStepTitle { get; } = Loc.T("modules.step1.title");
    public string RestoreStepBody { get; } = Loc.T("modules.step1.body");
    public string DontAskLabel { get; } = Loc.T("modules.step1.dontAsk");
    public string SkipLabel { get; } = Loc.T("modules.step1.skip");
    public string CreatePointLabel { get; } = Loc.T("modules.step1.create");
    public string AppliesKicker { get; } = Loc.T("modules.factApplies").ToUpperInvariant();
    public string RestorePointKicker { get; } = Loc.T("modules.factRestorePoint").ToUpperInvariant();
    public string PreviewLabel { get; } = Loc.T("modules.preview");
    public string CancelLabel { get; } = Loc.T("common.cancel");
    public string DoneLabel { get; } = Loc.T("common.close");
    public string ApplyNowLabel { get; } = Loc.T("modules.applyNow");
    public string ShowLogLabel { get; } = Loc.T("modules.showLog");
    public string CopyLogLabel { get; } = Loc.T("modules.copyLog");
    public string OpenLogLabel { get; } = Loc.T("modules.openLog");
    public string FactProfileKicker { get; } = Loc.T("modules.factProfile").ToUpperInvariant();
    public string FactModulesKicker { get; } = Loc.T("modules.factModules").ToUpperInvariant();
    public string FailedKicker { get; } = Loc.T("modules.failedSteps").ToUpperInvariant();

    public bool Not(bool value) => !value;

    public bool CanApply(bool hasSelection, bool isApplying) => hasSelection && !isApplying;

    public double Percent100(double progress) => progress * 100;

    public Visibility ToVisibility(bool value) =>
        value ? Visibility.Visible : Visibility.Collapsed;

    public Visibility VisibleWhenFalse(bool value) =>
        value ? Visibility.Collapsed : Visibility.Visible;

    // Result modal helpers
    public string ResultTitle(ApplyRunResult? run) =>
        run is null ? "" : run.WasDryRun
            ? Loc.T("modules.result.previewTitle")
            : run.HasFailedSteps
                ? Loc.T("modules.result.partialTitle")
                : Loc.T("modules.result.appliedTitle");

    public string ResultMessage(ApplyRunResult? run)
    {
        if (run is null)
        {
            return "";
        }

        if (run.WasDryRun)
        {
            return run.ModuleCount == 1
                ? Loc.T("modules.result.previewBodyOne")
                : string.Format(Loc.T("modules.result.previewBody"), run.ModuleCount);
        }

        return string.Format(
            Loc.T(run.ModuleCount == 1 ? "modules.result.appliedBodyOne" : "modules.result.appliedBody"),
            run.AppliedCount, run.ModuleCount);
    }

    public string ResultProfile(ApplyRunResult? run) => run?.ProfileName ?? "";

    public string ResultModules(ApplyRunResult? run) => run?.ModuleCount.ToString() ?? "";

    public string ResultRestorePoint(ApplyRunResult? run) => run?.RestorePointCreated switch
    {
        true => Loc.T("modules.factRestoreYes"),
        false => Loc.T("modules.factRestoreSkipped"),
        _ => Loc.T("modules.factRestoreNone"),
    };

    public string ResultLog(ApplyRunResult? run) => run?.LogText ?? "";

    public string ResultLogPath(ApplyRunResult? run) =>
        string.IsNullOrWhiteSpace(run?.LogPath)
            ? ""
            : string.Format(Loc.T("modules.logPath"), run!.LogPath);

    public Visibility ResultHasLogPath(ApplyRunResult? run) =>
        string.IsNullOrWhiteSpace(run?.LogPath) ? Visibility.Collapsed : Visibility.Visible;

    // Status glyph leading the result title, colored per outcome: green
    // check for a clean apply, orange triangle for a partial one, accent
    // eye for a read only preview.
    public string ResultIcon(ApplyRunResult? run)
    {
        if (run is null)
        {
            return "";
        }

        return run.WasDryRun ? "\uE890" : run.HasFailedSteps ? "\uE7BA" : "\uE73E";
    }

    public Brush ResultIconBrush(ApplyRunResult? run)
    {
        var key = run switch
        {
            { WasDryRun: true } => "OpsekAccentBrush",
            { HasFailedSteps: true } => "OpsekWarningBrush",
            _ => "OpsekSuccessBrush",
        };
        return ThemeBrushes.Get(this, key);
    }

    // Visibility returning helpers: bool returning functions bound to a
    // Visibility property trip an x:Bind code generation bug.
    public Visibility ResultHasFailed(ApplyRunResult? run) =>
        run?.HasFailedSteps == true ? Visibility.Visible : Visibility.Collapsed;

    public Visibility ResultIsPreview(ApplyRunResult? run) =>
        run?.WasDryRun == true ? Visibility.Visible : Visibility.Collapsed;

    public object ResultFailedSteps(ApplyRunResult? run) =>
        run is null
            ? Array.Empty<string>()
            : run.FailedSteps.Select(f => $"{f.ModuleName}: {f.Message}").ToList();

    public Visibility ToVisibility(bool? value) =>
        value == true ? Visibility.Visible : Visibility.Collapsed;

    // Handlers
    private void OnApplyClicked(object sender, RoutedEventArgs e) => ViewModel.BeginApply();

    private void OnRecommendedChecked(object sender, RoutedEventArgs e)
    {
        if (!ViewModel.IsRecommendedActive)
        {
            ViewModel.SelectRecommendedPreset();
        }
    }

    private void OnStrictChecked(object sender, RoutedEventArgs e)
    {
        if (!ViewModel.IsStrictActive)
        {
            ViewModel.SelectStrictPreset();
        }
    }

    private async void OnOpenModuleSettings(object sender, RoutedEventArgs e)
    {
        if (sender is not Button { Tag: string tag } || string.IsNullOrWhiteSpace(tag))
        {
            return;
        }

        if (DiskEncryptionSettingsLauncher.Handles(tag))
        {
            await DiskEncryptionSettingsLauncher.OpenAsync();
            return;
        }

        if (Uri.TryCreate(tag, UriKind.Absolute, out var target))
        {
            await Windows.System.Launcher.LaunchUriAsync(target);
        }
    }

    private async void OnOpenModuleDocs(object sender, RoutedEventArgs e) =>
        await LaunchTaggedUriAsync(sender);

    private static async System.Threading.Tasks.Task LaunchTaggedUriAsync(object sender)
    {
        if (sender is Button { Tag: string uri } &&
            Uri.TryCreate(uri, UriKind.Absolute, out var target))
        {
            await Windows.System.Launcher.LaunchUriAsync(target);
        }
    }

    private void OnGateCancel(object sender, RoutedEventArgs e) => ViewModel.CancelModal();

    private void OnGateConfirm(object sender, RoutedEventArgs e) => ViewModel.ConfirmStrictGate();

    private void OnRestoreCancel(object sender, RoutedEventArgs e) => ViewModel.CancelModal();

    private void OnRestoreSkip(object sender, RoutedEventArgs e) => ViewModel.ChooseRestorePoint(create: false);

    private void OnRestoreCreate(object sender, RoutedEventArgs e) => ViewModel.ChooseRestorePoint(create: true);

    private void OnConfirmCancel(object sender, RoutedEventArgs e) => ViewModel.CancelModal();

    private async void OnConfirmPreview(object sender, RoutedEventArgs e) =>
        await ViewModel.ConfirmApplyAsync(dryRun: true);

    private async void OnConfirmApply(object sender, RoutedEventArgs e) =>
        await ViewModel.ConfirmApplyAsync(dryRun: false);

    private void OnResultDone(object sender, RoutedEventArgs e) => ViewModel.DismissResult();

    private async void OnResultApplyNow(object sender, RoutedEventArgs e) =>
        await ViewModel.ApplyNowAsync();

    private void OnCopyLogClicked(object sender, RoutedEventArgs e)
    {
        var text = ResultLog(ViewModel.RunResult);
        var path = ResultLogPath(ViewModel.RunResult);
        if (!string.IsNullOrWhiteSpace(path))
        {
            text = string.IsNullOrWhiteSpace(text) ? path : text + "\n\n" + path;
        }

        if (string.IsNullOrWhiteSpace(text))
        {
            return;
        }

        var package = new Windows.ApplicationModel.DataTransfer.DataPackage();
        package.SetText(text);
        Windows.ApplicationModel.DataTransfer.Clipboard.SetContent(package);
    }

    private async void OnOpenLogClicked(object sender, RoutedEventArgs e)
    {
        var path = ViewModel.RunResult?.LogPath;
        if (string.IsNullOrWhiteSpace(path) || !System.IO.File.Exists(path))
        {
            return;
        }

        var folder = System.IO.Path.GetDirectoryName(path);
        if (string.IsNullOrWhiteSpace(folder))
        {
            return;
        }

        await Windows.System.Launcher.LaunchFolderPathAsync(folder);
    }
}
