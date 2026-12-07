using System.Collections.ObjectModel;
using System.Globalization;
using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using OpsekHardening.Domain;
using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.Entities;
using OpsekHardening.Domain.UseCases;
using OpsekHardening.Features.Shared;
using OpsekHardening.Localization;

namespace OpsekHardening.Features.Dashboard;

/// <summary>
/// Dashboard state machine. It stays Idle until a scan starts, then shows a
/// live scan, then the settled score board. A scan starts only from a user
/// action: Run security check, or a completed apply on the Modules screen,
/// after which MainWindow starts a new scan.
/// </summary>
public sealed partial class DashboardViewModel : ObservableObject
{
    private readonly RunSecurityAuditUseCase _runAudit;
    private readonly ISettingsStore _settingsStore;

    public DashboardViewModel(
        RunSecurityAuditUseCase runAudit,
        ApplyModulesUseCase applyModules,
        ISettingsStore settingsStore,
        DeviceInfo deviceInfo)
    {
        _runAudit = runAudit;
        _settingsStore = settingsStore;
        Apply = new HardeningApplyEngine(applyModules);
        // Apply is a separate observable object. When IsApplying changes, the
        // action states are raised again, so the buttons are disabled during
        // the run.
        Apply.PropertyChanged += (_, e) =>
        {
            if (e.PropertyName == nameof(HardeningApplyEngine.IsApplying))
            {
                OnPropertyChanged(nameof(IsRecommendedEnabled));
                OnPropertyChanged(nameof(IsParanoidEnabled));
                OnPropertyChanged(nameof(ShowRecommendedClear));
                OnPropertyChanged(nameof(ShowParanoidClear));
            }
        };
        DeviceLine = deviceInfo.TitleBarLine;
        CategoryTiles = new ObservableCollection<CategoryTileViewModel>(
            Enum.GetValues<ModuleGroup>().Select(g => new CategoryTileViewModel(g)));
        _expectedCount = ModuleCatalog.All.Count;
    }

    public string DeviceLine { get; }

    /// <summary>Apply engine of this view model. DashboardPage binds nothing to it,
    /// and nothing calls ApplyRecommendedAsync or ApplyParanoidAsync.
    /// ModulesViewModel has its own instance.</summary>
    public HardeningApplyEngine Apply { get; }

    public ObservableCollection<CheckRowViewModel> Rows { get; } = [];

    public ObservableCollection<CategoryTileViewModel> CategoryTiles { get; }

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(IsIdle))]
    [NotifyPropertyChangedFor(nameof(HasSummary))]
    [NotifyPropertyChangedFor(nameof(RunButtonLabel))]
    [NotifyPropertyChangedFor(nameof(Score))]
    [NotifyPropertyChangedFor(nameof(BandName))]
    [NotifyPropertyChangedFor(nameof(GaugeProgress))]
    [NotifyPropertyChangedFor(nameof(GaugeScoreText))]
    [NotifyPropertyChangedFor(nameof(ScoreHeadline))]
    [NotifyPropertyChangedFor(nameof(ScoreSubhead))]
    [NotifyPropertyChangedFor(nameof(IsRecommendedEnabled))]
    [NotifyPropertyChangedFor(nameof(IsParanoidEnabled))]
    [NotifyPropertyChangedFor(nameof(ShowRecommendedClear))]
    [NotifyPropertyChangedFor(nameof(ShowParanoidClear))]
    private bool _isRunning;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(IsIdle))]
    [NotifyPropertyChangedFor(nameof(HasSummary))]
    [NotifyPropertyChangedFor(nameof(RunButtonLabel))]
    [NotifyPropertyChangedFor(nameof(Score))]
    [NotifyPropertyChangedFor(nameof(BandName))]
    [NotifyPropertyChangedFor(nameof(GaugeProgress))]
    [NotifyPropertyChangedFor(nameof(GaugeScoreText))]
    [NotifyPropertyChangedFor(nameof(ScoreHeadline))]
    [NotifyPropertyChangedFor(nameof(ScoreSubhead))]
    [NotifyPropertyChangedFor(nameof(ActionsUnlocked))]
    [NotifyPropertyChangedFor(nameof(CanApplyRecommended))]
    [NotifyPropertyChangedFor(nameof(CanApplyParanoid))]
    [NotifyPropertyChangedFor(nameof(IsRecommendedEnabled))]
    [NotifyPropertyChangedFor(nameof(IsParanoidEnabled))]
    [NotifyPropertyChangedFor(nameof(ShowRecommendedClear))]
    [NotifyPropertyChangedFor(nameof(ShowParanoidClear))]
    private SecurityAuditSummary? _summary;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(Score))]
    [NotifyPropertyChangedFor(nameof(BandName))]
    [NotifyPropertyChangedFor(nameof(ScoreHeadline))]
    [NotifyPropertyChangedFor(nameof(ScoreSubhead))]
    [NotifyPropertyChangedFor(nameof(GaugeProgress))]
    [NotifyPropertyChangedFor(nameof(GaugeScoreText))]
    private int _scorePercent;

    [ObservableProperty]
    private string _progressLabel = "";

    [ObservableProperty]
    private double _progress;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasError))]
    private string? _errorMessage;

    [ObservableProperty]
    private string _currentCheckLabel = "";

    public bool HasError => ErrorMessage is not null;

    /// <summary>Score for the gauge, null while idle so it reads as "no audit yet".</summary>
    public int? Score => IsIdle ? null : ScorePercent;

    /// <summary>Band name fed to the gauge tint: Strong, Fair, Weak or Unknown.</summary>
    public string BandName => SecurityScoreBandFactory.FromScore(Score).ToString();

    /// <summary>Short verdict shown beside the gauge.</summary>
    public string ScoreHeadline => SecurityScoreBandFactory.FromScore(Score) switch
    {
        SecurityScoreBand.Strong => Loc.T("dashboard.band.strong.title"),
        SecurityScoreBand.Fair => Loc.T("dashboard.band.fair.title"),
        SecurityScoreBand.Weak => Loc.T("dashboard.band.weak.title"),
        _ => Loc.T("dashboard.band.unknown.title"),
    };

    /// <summary>One line of guidance under the verdict.</summary>
    public string ScoreSubhead => SecurityScoreBandFactory.FromScore(Score) switch
    {
        SecurityScoreBand.Strong => Loc.T("dashboard.band.strong.sub"),
        SecurityScoreBand.Fair => Loc.T("dashboard.band.fair.sub"),
        SecurityScoreBand.Weak => Loc.T("dashboard.band.weak.sub"),
        _ => Loc.T("dashboard.band.unknown.sub"),
    };

    /// <summary>Ring fill fraction, 0 to 1.</summary>
    public double GaugeProgress => (Score ?? 0) / 100.0;

    /// <summary>Center number, or "-" when there is no audit yet.</summary>
    public string GaugeScoreText => Score is int s ? s.ToString(CultureInfo.InvariantCulture) : "-";

    public bool IsIdle => !IsRunning && Summary is null;

    public bool HasSummary => Summary is not null && !IsRunning;

    public string RunButtonLabel =>
        Summary is null ? Loc.T("dashboard.runCheck") : Loc.T("dashboard.runAgain");

    public string IdleHint => Loc.T("dashboard.idleHint");

    // MARK: Score summary (gauge, tick strip, results table)

    /// <summary>True after an apply changed the system since this score.</summary>
    [ObservableProperty]
    private bool _isStale;

    /// <summary>Called when an apply or restore lands after a scan.</summary>
    public void MarkStale()
    {
        if (Summary is not null)
        {
            IsStale = true;
        }
    }

    /// <summary>Scored check total: the catalog before a scan, the script's own count once it reports one.</summary>
    public int ExpectedCheckCount => Math.Max(_expectedCount, Rows.Count);

    /// <summary>Big numeral while scanning: completion percent, capped at 99.
    /// Derived from the landed rows so it always agrees with the caption.</summary>
    public string ScanPercentText =>
        Math.Min(99, (int)Math.Round(100.0 * Rows.Count / Math.Max(1, ExpectedCheckCount)))
            .ToString(CultureInfo.InvariantCulture);

    /// <summary>Big numeral once done.</summary>
    public string ScoreValueText => Summary is null ? "-" : ScorePercent.ToString(CultureInfo.InvariantCulture);

    public string ScannedAtLabel => Summary is null
        ? ""
        // The app language's time format, like the rest of the app, not the Windows one.
        : string.Format(Loc.T("dashboard.scannedAt"), Summary.CompletedAt.ToLocalTime().ToString("t", Loc.Culture));

    public string PassedChipText => string.Format(Loc.T("dashboard.passedChip"), Summary?.OkCount ?? 0);

    public int ToFixCount => Summary is null ? 0 : Summary.WarnCount + Summary.FailCount;

    public bool HasToFix => ToFixCount > 0;

    public string ToFixChipText => string.Format(Loc.T("dashboard.toFixChip"), ToFixCount);

    public string OutOfDateText => Loc.T("dashboard.outOfDate");

    /// <summary>The score strip: one tick per check in arrival order, padded while live.</summary>
    public IReadOnlyList<int> OverallTicks
    {
        get
        {
            if (Rows.Count == 0)
            {
                return [];
            }

            // Not applicable checks are not scored, so they get no tick.
            var ticks = Rows
                .Where(r => r.Status != CheckStatus.NotApplicable)
                .Select(r => r.Status == CheckStatus.Ok ? 1 : 2)
                .ToList();
            if (IsRunning)
            {
                var pending = ExpectedCheckCount - Rows.Count;
                for (var i = 0; i < pending; i++)
                {
                    ticks.Add(i == 0 ? 3 : 0);
                }
            }

            return ticks;
        }
    }

    public string TickCaption
    {
        get
        {
            if (IsRunning)
            {
                return string.Format(Loc.T("dashboard.checksCaption"), Rows.Count.ToString("00"), ExpectedCheckCount);
            }

            if (Summary is { Total: > 0 })
            {
                // Same denominator as AllPassedText: not applicable checks get no tick.
                var scored = Summary.ScoredTotal;
                return string.Format(Loc.T("dashboard.checksCaption"), scored.ToString("00"), scored);
            }

            return string.Format(Loc.T("dashboard.checksCaption"), "00", ExpectedCheckCount);
        }
    }

    /// <summary>Footer caption while scanning: "42%  (8 of 19 checks)".
    /// Same row based numerator as the big percent so they never disagree.</summary>
    public string FooterRunText => string.Format(
        Loc.T("dashboard.footerRun"),
        Math.Min(99, (int)Math.Round(100.0 * Rows.Count / Math.Max(1, ExpectedCheckCount))),
        Rows.Count,
        ExpectedCheckCount);

    public bool AllPassed => HasSummary && Summary is { Total: > 0 } && ToFixCount == 0;

    public string AllPassedText => string.Format(Loc.T("dashboard.allPassed"), Summary?.ScoredTotal ?? 0);

    /// <summary>The footer shows exactly one action at a time.</summary>
    public bool FixVisible => !IsRunning && !AllPassed;

    /// <summary>Findings an apply can fix: the failing modules that are not
    /// check only. Warnings and check only findings need manual steps.</summary>
    public int FixableCount => FailingModuleIds.Count;

    /// <summary>The "to fix" chip counts every finding. When some need manual
    /// steps the button names that total too ("8 to fix", "Fix 7 of 8
    /// findings"), so the two numbers read as one.</summary>
    public string FixButtonText => FixableCount switch
    {
        0 => Loc.T("dashboard.fixFindings"),
        _ when FixableCount < ToFixCount =>
            string.Format(Loc.T("dashboard.fixSomeFindings"), FixableCount, ToFixCount),
        1 => Loc.T("dashboard.fixOneFinding"),
        _ => string.Format(Loc.T("dashboard.fixNFindings"), FixableCount),
    };

    public bool IsFixEnabled => HasSummary && FixableCount > 0;

    /// <summary>Catalog ids of the remediable modules that currently fail. The Fix button applies them.</summary>
    public IReadOnlyCollection<string> FailingModuleIds =>
        Summary is null
            ? []
            : Summary.Results
                .Where(r => r.Status == CheckStatus.Fail
                    && r.Module is { } m && ModuleAvailability.CanApply(m))
                .Select(r => r.Module!.Id)
                .ToHashSet(StringComparer.OrdinalIgnoreCase);

    private CategoryTileViewModel? _activeTile;

    private void RaiseBoardChanged()
    {
        OnPropertyChanged(nameof(ExpectedCheckCount));
        OnPropertyChanged(nameof(ScanPercentText));
        OnPropertyChanged(nameof(ScoreValueText));
        OnPropertyChanged(nameof(ScannedAtLabel));
        OnPropertyChanged(nameof(PassedChipText));
        OnPropertyChanged(nameof(ToFixCount));
        OnPropertyChanged(nameof(HasToFix));
        OnPropertyChanged(nameof(ToFixChipText));
        OnPropertyChanged(nameof(OverallTicks));
        OnPropertyChanged(nameof(TickCaption));
        OnPropertyChanged(nameof(FooterRunText));
        OnPropertyChanged(nameof(AllPassed));
        OnPropertyChanged(nameof(AllPassedText));
        OnPropertyChanged(nameof(FixVisible));
        OnPropertyChanged(nameof(FixableCount));
        OnPropertyChanged(nameof(FixButtonText));
        OnPropertyChanged(nameof(IsFixEnabled));
    }

    // MARK: Apply actions

    /// <summary>The apply actions unlock only after an audit has found what to fix.</summary>
    public bool ActionsUnlocked => Summary is not null;

    public IReadOnlyList<HardeningModule> RecommendedModules => ModuleCatalog.RecommendedSelection;

    public IReadOnlyList<HardeningModule> ParanoidModules =>
        ModuleCatalog.StrictSelection.Where(ModuleAvailability.IsAvailable).ToList();

    /// <summary>The Recommended preset still has at least one fixable failing control.</summary>
    public bool CanApplyRecommended => HasFixable(RecommendedModules);

    /// <summary>Same, for the full Paranoid catalog.</summary>
    public bool CanApplyParanoid => HasFixable(ParanoidModules);

    public bool IsRecommendedEnabled =>
        ActionsUnlocked && !IsRunning && !Apply.IsApplying && CanApplyRecommended;

    public bool IsParanoidEnabled =>
        ActionsUnlocked && !IsRunning && !Apply.IsApplying && CanApplyParanoid;

    /// <summary>Show the "already in place" note when the profile is audited, idle and has nothing left to fix.</summary>
    public bool ShowRecommendedClear =>
        ActionsUnlocked && !IsRunning && !Apply.IsApplying && !CanApplyRecommended;

    public bool ShowParanoidClear =>
        ActionsUnlocked && !IsRunning && !Apply.IsApplying && !CanApplyParanoid;

    /// <summary>True when the restore point policy is Ask. The confirm dialog then offers a checkbox.</summary>
    public bool OffersRestorePointChoice =>
        _settingsStore.Load().RestorePoints == RestorePointPolicy.Ask;

    /// <summary>What the restore point checkbox defaults to (off only when the policy is Never).</summary>
    public bool DefaultCreateRestorePoint =>
        _settingsStore.Load().RestorePoints != RestorePointPolicy.Never;

    public Task ApplyRecommendedAsync(bool createRestorePoint) =>
        Apply.RunAsync(Loc.T("modules.presetRecommended"), RecommendedModules, createRestorePoint);

    public Task ApplyParanoidAsync(bool createRestorePoint) =>
        Apply.RunAsync(Loc.T("dashboard.paranoid"), ParanoidModules, createRestorePoint);

    /// <summary>
    /// A preset is fixable when at least one remediable module (not check-only)
    /// is currently FAIL. WARN never triggers Apply in the script.
    /// </summary>
    private bool HasFixable(IReadOnlyList<HardeningModule> preset)
    {
        if (Summary is null)
        {
            return false;
        }

        var ids = preset
            .Where(ModuleAvailability.CanApply)
            .Select(m => m.Id)
            .ToHashSet(StringComparer.OrdinalIgnoreCase);

        return Summary.Results.Any(r =>
            r.Status == CheckStatus.Fail
            && r.Module is { } m && ids.Contains(m.Id));
    }

    private int _expectedCount;
    private int _completedCount;

    [RelayCommand(IncludeCancelCommand = true)]
    private async Task RunAuditAsync(CancellationToken cancellationToken)
    {
        if (IsRunning)
        {
            return;
        }

        IsRunning = true;
        ErrorMessage = null;
        IsStale = false;
        Rows.Clear();
        Summary = null;
        ScorePercent = 0;
        Progress = 0;
        _expectedCount = ModuleCatalog.All.Count;
        _completedCount = 0;
        _activeTile = null;
        ProgressLabel = Loc.T("dashboard.scanning");
        CurrentCheckLabel = Loc.T("dashboard.startingChecks");
        foreach (var tile in CategoryTiles)
        {
            tile.BeginScan();
        }

        RaiseBoardChanged();

        try
        {
            await foreach (var evt in _runAudit.Stream(cancellationToken))
            {
                Handle(evt);
            }
        }
        catch (ElevationCancelledException)
        {
            ErrorMessage = Loc.T("dashboard.elevationCancelled");
        }
        catch (OperationCanceledException)
        {
        }
        catch (Exception ex)
        {
            ErrorMessage = ex.Message;
        }
        finally
        {
            IsRunning = false;
            if (Summary is null)
            {
                Rows.Clear();
                foreach (var tile in CategoryTiles)
                {
                    tile.ResetIdle();
                }
            }

            RaiseBoardChanged();
        }
    }

    private void Handle(AuditEvent evt)
    {
        switch (evt)
        {
            case AuditEvent.Started started when started.ModuleCount > 0:
                _expectedCount = started.ModuleCount;
                RaiseBoardChanged();
                break;

            case AuditEvent.Row row:
                Rows.Add(new CheckRowViewModel(row.Result));
                _completedCount++;
                CurrentCheckLabel = ModuleText.TitleForScriptName(row.Result.ModuleName);
                StreamToTile(row.Result);
                UpdateLiveProgress();
                RaiseBoardChanged();
                break;

            case AuditEvent.ModuleError:
                _completedCount++;
                UpdateLiveProgress();
                RaiseBoardChanged();
                break;

            case AuditEvent.Finished finished:
                Summary = finished.Summary;
                ScorePercent = finished.Summary.Score;
                Progress = 1;
                ProgressLabel = "";
                CurrentCheckLabel = "";
                _activeTile?.SetActive(false);
                _activeTile = null;
                foreach (var rowVm in Rows)
                {
                    rowVm.PromoteToSeverity();
                }

                foreach (var tile in CategoryTiles)
                {
                    tile.Finish(finished.Summary.CategoryBreakdowns
                        .First(b => b.Group == tile.Group));
                }

                RaiseBoardChanged();
                break;
        }
    }

    /// <summary>Feeds a live row into its category cell and moves the Scanning marker.</summary>
    private void StreamToTile(SecurityCheckResult result)
    {
        if (result.Group is not { } group)
        {
            return;
        }

        var tile = CategoryTiles.FirstOrDefault(t => t.Group == group);
        if (tile is null)
        {
            return;
        }

        if (!ReferenceEquals(_activeTile, tile))
        {
            _activeTile?.SetActive(false);
            _activeTile = tile;
            tile.SetActive(true);
        }

        tile.Append(result.Status);
    }

    private void UpdateLiveProgress()
    {
        if (_expectedCount <= 0)
        {
            return;
        }

        Progress = Math.Min(0.99, (double)_completedCount / _expectedCount);
        ProgressLabel = $"{_completedCount}/{_expectedCount}";

        // The live score stops at 99 until the summary arrives. Only the
        // finished scan sets the final number.
        var okSoFar = Rows.Count(r => r.Status == CheckStatus.Ok);
        var warnSoFar = Rows.Count(r => r.Status == CheckStatus.Warn);
        var scored = Rows.Count(r => r.Status != CheckStatus.NotApplicable);
        if (scored > 0)
        {
            ScorePercent = Math.Min(99,
                (int)Math.Round(100.0 * (okSoFar + (0.5 * warnSoFar)) / scored));
        }
    }
}
