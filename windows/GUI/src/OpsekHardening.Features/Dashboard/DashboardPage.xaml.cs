using System;
using System.Collections.Generic;
using System.Collections.Specialized;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Input;
using Microsoft.UI.Xaml.Media;
using OpsekHardening.DesignSystem;
using OpsekHardening.Localization;

namespace OpsekHardening.Features.Dashboard;

/// <summary>
/// Read-only by design: a scan starts from an explicit click, or after an
/// apply on the Modules screen. The only other action is "Fix N findings",
/// which hands the failing modules to the Modules screen, where the apply
/// flow lives.
/// </summary>
public sealed partial class DashboardPage : UserControl
{
    public DashboardPage(DashboardViewModel viewModel)
    {
        ViewModel = viewModel;
        InitializeComponent();

        // While a scan runs, the list stays scrolled to the newest row. Once
        // the scan settles, the user controls the scroll again.
        ViewModel.Rows.CollectionChanged += OnRowsChanged;
        SizeChanged += (_, _) => UpdateRunLine();
        ViewModel.PropertyChanged += (_, e) =>
        {
            if (e.PropertyName == nameof(DashboardViewModel.Progress))
            {
                UpdateRunLine();
            }

            if (e.PropertyName == nameof(DashboardViewModel.IsRunning))
            {
                if (ViewModel.IsRunning)
                {
                    PulseStoryboard.Begin();
                    // Rows push in from the bottom with no scrollbar while scanning.
                    RowsScroller.VerticalScrollBarVisibility = ScrollBarVisibility.Hidden;
                }
                else
                {
                    PulseStoryboard.Stop();
                    RowsScroller.VerticalScrollBarVisibility = ScrollBarVisibility.Auto;
                    RowsScroller.ChangeView(null, 0, null, disableAnimation: true);
                }
            }
        };
    }

    /// <summary>
    /// Keeps the score card the same height as the 2 by 2 category grid,
    /// because WinUI Auto rows do not always stretch the shorter sibling.
    /// </summary>
    private void OnCategoryBentoSizeChanged(object sender, SizeChangedEventArgs e)
    {
        if (e.NewSize.Height > 0)
        {
            ScoreCard.MinHeight = e.NewSize.Height;
            ScoreCard.Height = e.NewSize.Height;
        }
    }

    /// <summary>The 2px accent run line grows edge to edge with completion.</summary>
    private void UpdateRunLine()
    {
        if (RunLine.Parent is FrameworkElement host)
        {
            var fraction = (double)ViewModel.Rows.Count / Math.Max(1, ViewModel.ExpectedCheckCount);
            RunLine.Width = Math.Max(0, host.ActualWidth * Math.Clamp(fraction, 0, 1));
        }
    }

    public DashboardViewModel ViewModel { get; }

    /// <summary>Raised when the user clicks Fix N findings.</summary>
    public event Action<IReadOnlyCollection<string>>? FixFindingsRequested;

    // Localized labels, read once at construction.
    public string ScoreKicker { get; } = Loc.T("dashboard.scoreTitle").ToUpperInvariant();
    public string NotScannedText { get; } = Loc.T("dashboard.notScanned");
    public string RunScanLabel { get; } = Loc.T("dashboard.runScan");
    public string RerunLabel { get; } = Loc.T("dashboard.runAgain");
    public string ScanInProgressText { get; } = Loc.T("dashboard.scanInProgress");
    public string ResultsAfterScanText { get; } = Loc.T("dashboard.resultsAfterScan");
    public string PassedWord { get; } = Loc.T("dashboard.passedWord");
    public string HeaderCheck { get; } = Loc.T("dashboard.tableCheck").ToUpperInvariant();
    public string HeaderResult { get; } = Loc.T("dashboard.tableResult").ToUpperInvariant();
    public string HeaderCategory { get; } = Loc.T("dashboard.tableCategory").ToUpperInvariant();
    public string HeaderImportance { get; } = Loc.T("dashboard.tableImportance").ToUpperInvariant();

    public CategoryTileViewModel TileAt(int index) => ViewModel.CategoryTiles[index];

    public double Percent100(double progress) => progress * 100;

    public string AllPassedUpper(string text) => (text ?? "").ToUpperInvariant();

    private void OnFixFindings(object sender, RoutedEventArgs e) =>
        FixFindingsRequested?.Invoke(ViewModel.FailingModuleIds);

    private void OnRowsChanged(object? sender, NotifyCollectionChangedEventArgs e)
    {
        if (ViewModel.IsRunning && e.Action == NotifyCollectionChangedAction.Add)
        {
            RowsScroller.ChangeView(null, RowsScroller.ScrollableHeight + 60, null, disableAnimation: true);
        }
    }

    // Row hover swaps the fill directly, without an animation, because it runs for every row of the table.
    private void OnRowPointerEntered(object sender, PointerRoutedEventArgs e)
    {
        if (sender is Grid row)
        {
            row.Background = ThemeBrushes.Get(this, "OpsekSurfaceBrush");
        }
    }

    private void OnRowPointerExited(object sender, PointerRoutedEventArgs e)
    {
        if (sender is Grid row)
        {
            row.Background = ThemeBrushes.Transparent;
        }
    }

    private void OnPlaceholderSized(object sender, SizeChangedEventArgs e)
    {
        var width = e.NewSize.Width - 40;
        if (width <= 0)
        {
            return;
        }

        DashA.X2 = width * 0.92;
        DashB.X2 = width * 0.78;
        DashC.X2 = width * 0.86;
    }
}
