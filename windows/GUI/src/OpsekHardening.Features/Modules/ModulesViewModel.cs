using System.Collections.ObjectModel;
using System.ComponentModel;
using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using OpsekHardening.Domain;
using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.Entities;
using OpsekHardening.Domain.UseCases;
using OpsekHardening.Features.Shared;
using OpsekHardening.Localization;

namespace OpsekHardening.Features.Modules;

/// <summary>
/// Modules screen: preset selector, per category checklists and the
/// apply flow. The whole selection runs in one elevated session, with a
/// System Restore point offered first.
/// </summary>
public sealed partial class ModulesViewModel : ObservableObject
{
    private readonly ISettingsStore _settingsStore;

    public ModulesViewModel(ApplyModulesUseCase applyModules, ISettingsStore settingsStore)
    {
        _settingsStore = settingsStore;
        Apply = new HardeningApplyEngine(applyModules);

        var items = ModuleCatalog.All.Select(m => new ModuleItemViewModel(m)).ToList();
        foreach (var item in items)
        {
            item.PropertyChanged += OnItemChanged;
        }

        Groups = new ObservableCollection<ModuleGroupViewModel>(
            Enum.GetValues<ModuleGroup>().Select(g =>
                new ModuleGroupViewModel(g, items.Where(i => i.Module.Group == g))));

        AllItems = items;
        SelectRecommendedPreset();
    }

    public IReadOnlyList<ModuleItemViewModel> AllItems { get; }

    public ObservableCollection<ModuleGroupViewModel> Groups { get; }

    /// <summary>The apply pipeline, shared with the dashboard.</summary>
    public HardeningApplyEngine Apply { get; }

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(SelectionLabel))]
    [NotifyPropertyChangedFor(nameof(HasSelection))]
    private int _selectionCount;

    [ObservableProperty]
    private bool _isRecommendedActive;

    [ObservableProperty]
    private bool _isStrictActive;

    [ObservableProperty]
    private bool _isCustomActive;

    /// <summary>Runnable means selected but not yet applied this session,
    /// so the Apply button disables once everything selected is locked in.</summary>
    public bool HasSelection => AllItems.Any(i => i.IsSelected && !i.IsApplied);

    public string SelectionLabel => $"{SelectionCount} {Loc.T("modules.selectedSuffix")}";

    /// <summary>Big numeral of the selection panel.</summary>
    public string SelectionCountText => SelectionCount.ToString();

    /// <summary>The Custom row count only reads while a custom set is active.</summary>
    public string CustomCountText => IsCustomActive && SelectionCount > 0
        ? SelectionCount.ToString()
        : "-";

    public string ApplyingTitle => Loc.T("modules.applying");

    /// <summary>In flight banner title, per preset.</summary>
    [ObservableProperty]
    private string _runTitle = "";

    // MARK: In window modal flow (strict gate, restore point / confirm
    // steps, then the operation result)

    /// <summary>Whether any modal is up; drives the scrim.</summary>
    public bool HasModal => IsStrictGateOpen || IsRestoreStepOpen || IsConfirmStepOpen || IsResultOpen;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasModal))]
    private bool _isStrictGateOpen;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasModal))]
    private bool _isRestoreStepOpen;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasModal))]
    private bool _isConfirmStepOpen;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasModal))]
    private bool _isResultOpen;

    /// <summary>The word the strict gate asks the user to type.</summary>
    public const string StrictGateWord = "STRICT";

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(IsStrictGateUnlocked))]
    private string _strictGateText = "";

    public bool IsStrictGateUnlocked =>
        string.Equals(StrictGateText.Trim(), StrictGateWord, StringComparison.OrdinalIgnoreCase);

    /// <summary>Facts of the pending apply, shown on the confirm step.</summary>
    [ObservableProperty]
    private string _pendingTitle = "";

    [ObservableProperty]
    private string _pendingAppliesSummary = "";

    [ObservableProperty]
    private string _pendingRestorePointFact = "";

    /// <summary>Persist the restore point choice when the user asks to.</summary>
    [ObservableProperty]
    private bool _dontAskRestorePoint;

    private ApplyPlan? _pendingPlan;
    private bool _pendingCreateRestorePoint;

    /// <summary>The settled run shown by the result modal.</summary>
    public ApplyRunResult? RunResult => Apply.LastRun;

    /// <summary>Starts the modal flow: strict gate, then the restore
    /// point step, then the confirm step.</summary>
    public void BeginApply()
    {
        var plan = BuildPlan();
        if (plan.Modules.Count == 0 || Apply.IsApplying)
        {
            return;
        }

        _pendingPlan = plan;
        _pendingCreateRestorePoint = plan.DefaultCreateRestorePoint;
        StrictGateText = "";
        DontAskRestorePoint = false;
        PendingTitle = IsRecommendedActive
            ? Loc.T("modules.confirmRecommended")
            : IsStrictActive
                ? Loc.T("modules.confirmStrict")
                : plan.Modules.Count == 1
                    ? Loc.T("modules.confirmCustomOne")
                    : string.Format(Loc.T("modules.confirmCustom"), plan.Modules.Count);
        PendingAppliesSummary = plan.Modules.Count == 1
            ? Loc.T("modules.appliesSummaryOne")
            : string.Format(Loc.T("modules.appliesSummary"), plan.Modules.Count);

        // The strict friction gate comes first: any selection covering the
        // whole Strict set must be typed through.
        if (CoversStrictSet() && plan.NeedsStrictConfirmation)
        {
            IsStrictGateOpen = true;
            return;
        }

        OpenRestoreStep(plan);
    }

    private bool CoversStrictSet()
    {
        var selected = AllItems
            .Where(i => i.IsSelected)
            .Select(i => i.Module.Id)
            .ToHashSet(StringComparer.OrdinalIgnoreCase);
        return ModuleCatalog.StrictSelection
            .Where(ModuleAvailability.CanApply)
            .All(m => selected.Contains(m.Id));
    }

    public void ConfirmStrictGate()
    {
        if (!IsStrictGateUnlocked || _pendingPlan is null)
        {
            return;
        }

        IsStrictGateOpen = false;
        OpenRestoreStep(_pendingPlan);
    }

    private void OpenRestoreStep(ApplyPlan plan)
    {
        if (plan.OffersRestorePointChoice)
        {
            IsRestoreStepOpen = true;
        }
        else
        {
            _pendingCreateRestorePoint = plan.DefaultCreateRestorePoint;
            OpenConfirmStep();
        }
    }

    /// <summary>Step one answered: create or skip the restore point. The
    /// Don't ask again choice is only persisted once the apply is actually
    /// confirmed at step two, so cancelling here leaves the policy untouched.</summary>
    public void ChooseRestorePoint(bool create)
    {
        _pendingCreateRestorePoint = create;
        IsRestoreStepOpen = false;
        OpenConfirmStep();
    }

    private void OpenConfirmStep()
    {
        PendingRestorePointFact = _pendingCreateRestorePoint
            ? Loc.T("modules.factRestoreYes")
            : Loc.T("modules.factRestoreSkipped");
        IsConfirmStepOpen = true;
    }

    /// <summary>Step two: run for real or as a read only preview.</summary>
    public async Task ConfirmApplyAsync(bool dryRun)
    {
        if (_pendingPlan is null)
        {
            return;
        }

        IsConfirmStepOpen = false;

        // Persist the restore point policy only now that the apply (or
        // preview) is actually confirmed. Cancelling earlier steps must
        // never flip the saved policy.
        if (DontAskRestorePoint)
        {
            try
            {
                _settingsStore.Update(s => s.RestorePoints = _pendingCreateRestorePoint
                    ? RestorePointPolicy.Always
                    : RestorePointPolicy.Never);
            }
            catch (Exception ex)
            {
                // A failed preference write must not crash the run or block the apply.
                System.Diagnostics.Debug.WriteLine($"Could not persist restore point policy: {ex.Message}");
            }
        }

        var plan = _pendingPlan;
        RunTitle = dryRun
            ? Loc.T("modules.previewing")
            : IsRecommendedActive
                ? Loc.T("modules.applyingRecommended")
                : IsStrictActive
                    ? Loc.T("modules.applyingStrict")
                    : Loc.T("modules.applying");

        await Apply.RunAsync(ActivePresetName, plan.Modules, _pendingCreateRestorePoint, dryRun);

        if (Apply.LastRun is { } run)
        {
            if (!run.WasDryRun)
            {
                MarkApplied(run.AppliedModuleNames);
            }

            OnPropertyChanged(nameof(RunResult));
            IsResultOpen = true;
        }
    }

    /// <summary>The result modal's "Apply now" after a clean preview.</summary>
    public async Task ApplyNowAsync()
    {
        IsResultOpen = false;
        await ConfirmApplyAsync(dryRun: false);
    }

    public void DismissResult() => IsResultOpen = false;

    public void CancelModal()
    {
        IsStrictGateOpen = false;
        IsRestoreStepOpen = false;
        IsConfirmStepOpen = false;
    }

    /// <summary>Locks the applied rows and keeps them selected.</summary>
    private void MarkApplied(IReadOnlyList<string> scriptNames)
    {
        var applied = scriptNames.ToHashSet(StringComparer.OrdinalIgnoreCase);
        foreach (var item in AllItems)
        {
            if (applied.Contains(item.Module.ScriptName) || applied.Contains(item.Module.Id))
            {
                item.IsApplied = true;
                item.IsSelected = true;
            }
        }

        RefreshDerivedState();
    }

    /// <summary>Snapshot of what an apply would run, for the confirmation dialog.</summary>
    public ApplyPlan BuildPlan()
    {
        // Applied rows stay lit and locked but are never re-run, so the plan
        // only carries the selection that has not been applied yet.
        var selected = AllItems
            .Where(i => i.IsSelected && !i.IsApplied && ModuleAvailability.CanApply(i.Module))
            .Select(i => i.Module)
            .ToList();
        var policy = _settingsStore.Load().RestorePoints;
        return new ApplyPlan(
            Modules: selected,
            OffersRestorePointChoice: policy == RestorePointPolicy.Ask,
            DefaultCreateRestorePoint: policy != RestorePointPolicy.Never,
            NeedsStrictConfirmation: _settingsStore.Load().ConfirmStrict);
    }

    [RelayCommand]
    public void SelectRecommendedPreset()
    {
        SetSelection(ModuleCatalog.RecommendedSelection);
    }

    [RelayCommand]
    public void SelectStrictPreset()
    {
        SetSelection(ModuleCatalog.StrictSelection);
    }

    [RelayCommand]
    public void ClearSelection()
    {
        foreach (var item in AllItems)
        {
            if (!item.IsApplied)
            {
                item.IsSelected = false;
            }
        }
        RefreshDerivedState();
    }

    /// <summary>
    /// Applies the current selection through the shared engine. The engine
    /// owns the live progress, the restore point notice, the completion message
    /// and the error, so the dashboard and this screen behave identically.
    /// </summary>
    public Task RunApplyAsync(ApplyPlan plan, bool createRestorePoint)
    {
        if (plan.Modules.Count == 0)
        {
            return Task.CompletedTask;
        }

        RunTitle = IsRecommendedActive
            ? Loc.T("modules.applyingRecommended")
            : IsStrictActive
                ? Loc.T("modules.applyingStrict")
                : Loc.T("modules.applying");

        return Apply.RunAsync(ActivePresetName, plan.Modules, createRestorePoint);
    }

    private string ActivePresetName =>
        IsRecommendedActive ? Loc.T("modules.presetRecommended")
        : IsStrictActive ? Loc.T("modules.presetStrict")
        : Loc.T("modules.presetCustom");

    /// <summary>
    /// The dashboard's "Fix N findings" action selects exactly the failing
    /// modules so the user lands here with the fix set ready to apply. The
    /// scan that sent them is newer than this session's applied marks, so
    /// those marks are cleared: a module that fails again can be applied again.
    /// An applied row must stay selected (it renders as locked and checked),
    /// so keeping the mark on a passing module would either leave a locked
    /// row unchecked or count it in the selection.
    /// </summary>
    public void PreselectFailing(IReadOnlyCollection<string> moduleIds)
    {
        var wanted = moduleIds.ToHashSet(StringComparer.OrdinalIgnoreCase);
        foreach (var item in AllItems)
        {
            // Check-only modules are never part of an apply plan.
            item.IsApplied = false;
            item.IsSelected = !item.Module.IsCheckOnly && wanted.Contains(item.Module.Id);
        }
        RefreshDerivedState();
    }

    private void SetSelection(IReadOnlyList<HardeningModule> modules)
    {
        var wanted = modules
            .Where(ModuleAvailability.CanApply)
            .Select(m => m.Id)
            .ToHashSet(StringComparer.OrdinalIgnoreCase);
        foreach (var item in AllItems)
        {
            item.IsSelected = item.IsApplied || wanted.Contains(item.Module.Id);
        }
        RefreshDerivedState();
    }

    private void OnItemChanged(object? sender, PropertyChangedEventArgs e)
    {
        if (e.PropertyName == nameof(ModuleItemViewModel.IsSelected))
        {
            RefreshDerivedState();
        }
    }

    private void RefreshDerivedState()
    {
        SelectionCount = AllItems.Count(i => i.IsSelected);

        var selectedIds = AllItems
            .Where(i => i.IsSelected)
            .Select(i => i.Module.Id)
            .ToHashSet(StringComparer.OrdinalIgnoreCase);

        // Presets never select check-only modules, so active-state compares
        // against the remediable subset of each preset.
        IsRecommendedActive = selectedIds.SetEquals(RemediableIds(ModuleCatalog.RecommendedSelection));
        IsStrictActive = selectedIds.SetEquals(RemediableIds(ModuleCatalog.StrictSelection));
        IsCustomActive = !IsRecommendedActive && !IsStrictActive;
        OnPropertyChanged(nameof(SelectionCountText));
        OnPropertyChanged(nameof(CustomCountText));
        OnPropertyChanged(nameof(HasSelection));
    }

    private static HashSet<string> RemediableIds(IEnumerable<HardeningModule> modules) =>
        modules
            .Where(ModuleAvailability.CanApply)
            .Select(m => m.Id)
            .ToHashSet(StringComparer.OrdinalIgnoreCase);
}

/// <summary>What an apply run would do, shown in the confirmation dialog.</summary>
public sealed record ApplyPlan(
    IReadOnlyList<HardeningModule> Modules,
    bool OffersRestorePointChoice,
    bool DefaultCreateRestorePoint,
    bool NeedsStrictConfirmation);
