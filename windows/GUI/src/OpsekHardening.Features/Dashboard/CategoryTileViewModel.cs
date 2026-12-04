using System.Collections.Generic;
using System.Linq;
using CommunityToolkit.Mvvm.ComponentModel;
using OpsekHardening.Domain.Entities;
using OpsekHardening.Features.Shared;
using OpsekHardening.Localization;

namespace OpsekHardening.Features.Dashboard;

/// <summary>
/// One cell of the 2 by 2 category grid: Not run, then Queued / Scanning /
/// partial counts while the scan streams, then OK or "N issues" once done.
/// </summary>
public sealed partial class CategoryTileViewModel : ObservableObject
{
    private readonly List<int> _liveTicks = [];
    private readonly int _catalogTotal;
    private int _expectedTotal;
    private int _livePassed;
    private bool _scanning;
    private bool _isActive;

    public CategoryTileViewModel(ModuleGroup group)
    {
        Group = group;
        _catalogTotal = ModuleCatalog.All.Count(m => m.Group == group);
        _expectedTotal = _catalogTotal;
        ResetIdle();
    }

    public ModuleGroup Group { get; }

    /// <summary>Uppercase kicker label of the cell.</summary>
    public string KickerText => Labels.ForGroup(Group).ToUpperInvariant();

    /// <summary>The quiet "passed" word next to the value.</summary>
    public string PassedWord { get; } = Loc.T("dashboard.passedWord");

    /// <summary>Segoe Fluent glyph for the category.</summary>
    public string Glyph => Group switch
    {
        ModuleGroup.AccessControl => "\uEA18",
        ModuleGroup.SystemHardening => "\uE713",
        ModuleGroup.Network => "\uE774",
        _ => "\uE72E",
    };

    [ObservableProperty]
    private string _valueText = "";

    [ObservableProperty]
    private bool _showPassedWord = true;

    [ObservableProperty]
    private IReadOnlyList<int> _tickStates = [];

    [ObservableProperty]
    private string _chipText = "";

    [ObservableProperty]
    private string _chipTone = "Quiet";

    /// <summary>Board at rest with no audit: placeholder counts and Not run.</summary>
    public void ResetIdle()
    {
        _scanning = false;
        _isActive = false;
        _liveTicks.Clear();
        _livePassed = 0;
        ValueText = $"0 / {_expectedTotal}";
        ShowPassedWord = true;
        TickStates = PendingTicks(_expectedTotal);
        ChipText = Loc.T("dashboard.chip.notRun");
        ChipTone = "Quiet";
    }

    /// <summary>A scan just started: every cell goes quiet and queued.</summary>
    public void BeginScan()
    {
        _expectedTotal = _catalogTotal;
        _scanning = true;
        _isActive = false;
        _liveTicks.Clear();
        _livePassed = 0;
        ValueText = $"0 / {_expectedTotal}";
        ShowPassedWord = true;
        TickStates = PendingTicks(_expectedTotal);
        ChipText = Loc.T("dashboard.chip.queued");
        ChipTone = "Quiet";
    }

    /// <summary>One live row landed in this category.</summary>
    public void Append(CheckStatus status)
    {
        if (!_scanning)
        {
            return;
        }

        if (status == CheckStatus.NotApplicable)
        {
            // Not scored: the check gives back its slot in the cell.
            _expectedTotal = System.Math.Max(_liveTicks.Count, _expectedTotal - 1);
        }
        else
        {
            _liveTicks.Add(status == CheckStatus.Ok ? 1 : 2);
            if (status == CheckStatus.Ok)
            {
                _livePassed++;
            }
        }

        var total = System.Math.Max(_expectedTotal, _liveTicks.Count);
        ValueText = $"{_livePassed} / {total}";
        PublishLiveTicks(total);
        RefreshScanChip(total);
    }

    /// <summary>Marks whether the newest live row belongs to this cell.</summary>
    public void SetActive(bool active)
    {
        if (_isActive == active)
        {
            return;
        }

        _isActive = active;
        if (_scanning)
        {
            var total = System.Math.Max(_expectedTotal, _liveTicks.Count);
            PublishLiveTicks(total);
            RefreshScanChip(total);
        }
    }

    /// <summary>The audit finished; settle on the category breakdown.</summary>
    public void Finish(CategoryBreakdown breakdown)
    {
        _scanning = false;
        _isActive = false;
        _expectedTotal = breakdown.Total > 0 ? breakdown.Total : _expectedTotal;

        if (breakdown.Total == 0)
        {
            ValueText = "·";
            ShowPassedWord = false;
            TickStates = PendingTicks(_expectedTotal);
            ChipText = Loc.T("dashboard.chip.noChecks");
            ChipTone = "Quiet";
            return;
        }

        ValueText = $"{breakdown.OkCount} / {breakdown.Total}";
        ShowPassedWord = true;
        TickStates = breakdown.Results
            .Select(r => r.Status == CheckStatus.Ok ? 1 : 2)
            .ToList();

        var issues = breakdown.Total - breakdown.OkCount;
        if (issues == 0)
        {
            ChipText = Loc.T("dashboard.chip.ok");
            ChipTone = "Success";
        }
        else
        {
            ChipText = issues == 1
                ? Loc.T("dashboard.chip.oneIssue")
                : string.Format(Loc.T("dashboard.chip.issues"), issues);
            ChipTone = "Warning";
        }
    }

    private void PublishLiveTicks(int total)
    {
        var ticks = new List<int>(_liveTicks);
        var pending = total - ticks.Count;
        for (var i = 0; i < pending; i++)
        {
            ticks.Add(_isActive && i == 0 ? 3 : 0);
        }

        TickStates = ticks;
    }

    private void RefreshScanChip(int total)
    {
        if (_isActive)
        {
            ChipText = Loc.T("dashboard.chip.scanning");
            ChipTone = "Accent";
            return;
        }

        if (_liveTicks.Count == 0)
        {
            ChipText = Loc.T("dashboard.chip.queued");
            ChipTone = "Quiet";
            return;
        }

        if (_liveTicks.Count >= total)
        {
            var issues = _liveTicks.Count(t => t != 1);
            if (issues == 0)
            {
                ChipText = Loc.T("dashboard.chip.ok");
                ChipTone = "Success";
            }
            else
            {
                ChipText = issues == 1
                    ? Loc.T("dashboard.chip.oneIssue")
                    : string.Format(Loc.T("dashboard.chip.issues"), issues);
                ChipTone = "Warning";
            }

            return;
        }

        ChipText = $"{_liveTicks.Count} / {total}";
        ChipTone = "Quiet";
    }

    private static IReadOnlyList<int> PendingTicks(int count) =>
        Enumerable.Repeat(0, System.Math.Max(count, 1)).ToList();
}
