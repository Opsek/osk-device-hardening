using System;
using System.Collections.Generic;
using System.Linq;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace OpsekHardening.DesignSystem.Controls;

/// <summary>
/// One thin rounded bar per check, colored by outcome. Passes are green,
/// anything needing attention ticks brand orange, pending bars use a
/// muted hairline tint, and the active bar uses the primary text color.
/// </summary>
public sealed class TickStrip : UserControl
{
    /// <summary>Segment states: 0 pending, 1 pass, 2 attention, 3 active.</summary>
    public static readonly DependencyProperty SegmentsProperty = DependencyProperty.Register(
        nameof(Segments), typeof(IReadOnlyList<int>), typeof(TickStrip),
        new PropertyMetadata(null, OnStripChanged));

    /// <summary>Bar count when no audit has run yet.</summary>
    public static readonly DependencyProperty PlaceholderCountProperty = DependencyProperty.Register(
        nameof(PlaceholderCount), typeof(int), typeof(TickStrip),
        new PropertyMetadata(20, OnStripChanged));

    public static readonly DependencyProperty TickHeightProperty = DependencyProperty.Register(
        nameof(TickHeight), typeof(double), typeof(TickStrip),
        new PropertyMetadata(6.0, OnStripChanged));

    private readonly Grid _grid = new() { ColumnSpacing = 3 };

    public TickStrip()
    {
        Content = _grid;
        IsTabStop = false;
        ActualThemeChanged += (_, _) => Rebuild();
        Loaded += (_, _) => Rebuild();
    }

    public IReadOnlyList<int>? Segments
    {
        get => (IReadOnlyList<int>?)GetValue(SegmentsProperty);
        set => SetValue(SegmentsProperty, value);
    }

    public int PlaceholderCount
    {
        get => (int)GetValue(PlaceholderCountProperty);
        set => SetValue(PlaceholderCountProperty, value);
    }

    public double TickHeight
    {
        get => (double)GetValue(TickHeightProperty);
        set => SetValue(TickHeightProperty, value);
    }

    private static void OnStripChanged(DependencyObject d, DependencyPropertyChangedEventArgs e) =>
        ((TickStrip)d).Rebuild();

    private void Rebuild()
    {
        var states = Segments is { Count: > 0 }
            ? Segments
            : Enumerable.Repeat(0, Math.Max(PlaceholderCount, 1)).ToList();

        _grid.Children.Clear();
        _grid.ColumnDefinitions.Clear();

        for (var i = 0; i < states.Count; i++)
        {
            _grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            var bar = new Border
            {
                Height = TickHeight,
                CornerRadius = new CornerRadius(2),
                Background = BrushFor(states[i]),
                VerticalAlignment = VerticalAlignment.Center,
            };
            Grid.SetColumn(bar, i);
            _grid.Children.Add(bar);
        }
    }

    private Brush BrushFor(int state) => state switch
    {
        1 => Resolve("OpsekSuccessBrush"),
        2 => Resolve("OpsekAccentBrush"),
        3 => Resolve("OpsekTextPrimaryBrush"),
        _ => Resolve("OpsekLine12Brush"),
    };

    private Brush Resolve(string key) => global::OpsekHardening.DesignSystem.ThemeBrushes.Get(this, key);
}
