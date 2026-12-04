using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace OpsekHardening.DesignSystem.Controls;

/// <summary>
/// Uppercase mono pill for the dashboard: "7 PASSED", "SCANNING", "NOT RUN".
/// Tones: Quiet, Accent, Success, Warning, Danger.
/// </summary>
public sealed partial class DashChip : UserControl
{
    public static readonly DependencyProperty TextProperty = DependencyProperty.Register(
        nameof(Text), typeof(string), typeof(DashChip),
        new PropertyMetadata("", OnTextChanged));

    public static readonly DependencyProperty ToneProperty = DependencyProperty.Register(
        nameof(Tone), typeof(string), typeof(DashChip),
        new PropertyMetadata("Quiet", OnToneChanged));

    public static readonly DependencyProperty CompactProperty = DependencyProperty.Register(
        nameof(Compact), typeof(bool), typeof(DashChip),
        new PropertyMetadata(false, OnCompactChanged));

    public DashChip()
    {
        InitializeComponent();
        Loaded += (_, _) =>
        {
            ApplyText();
            ApplyTone();
            ApplyCompact();
        };
    }

    public string Text
    {
        get => (string)GetValue(TextProperty);
        set => SetValue(TextProperty, value);
    }

    /// <summary>"Quiet", "Accent", "Success", "Warning" or "Danger".</summary>
    public string Tone
    {
        get => (string)GetValue(ToneProperty);
        set => SetValue(ToneProperty, value);
    }

    /// <summary>The smaller 9pt variant for tiles and module rows (score card keeps 9.5).</summary>
    public bool Compact
    {
        get => (bool)GetValue(CompactProperty);
        set => SetValue(CompactProperty, value);
    }

    private static void OnTextChanged(DependencyObject d, DependencyPropertyChangedEventArgs e) =>
        ((DashChip)d).ApplyText();

    private static void OnToneChanged(DependencyObject d, DependencyPropertyChangedEventArgs e) =>
        ((DashChip)d).ApplyTone();

    private static void OnCompactChanged(DependencyObject d, DependencyPropertyChangedEventArgs e) =>
        ((DashChip)d).ApplyCompact();

    private void ApplyCompact()
    {
        Label.FontSize = Compact ? 9 : 9.5;
        Label.CharacterSpacing = Compact ? 100 : 84;
        Pill.Padding = Compact ? new Thickness(8, 2, 8, 2) : new Thickness(9, 3, 9, 3);
    }

    private void ApplyText() => Label.Text = (Text ?? "").ToUpperInvariant();

    private void ApplyTone()
    {
        var state = Tone is "Accent" or "Success" or "Warning" or "Danger" ? Tone : "Quiet";
        VisualStateManager.GoToState(this, state, useTransitions: false);
    }
}
