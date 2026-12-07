using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace OpsekHardening.DesignSystem.Controls;

/// <summary>Fixed width severity pill for the results table.</summary>
public sealed partial class ImportancePill : UserControl
{
    public static readonly DependencyProperty TextProperty = DependencyProperty.Register(
        nameof(Text), typeof(string), typeof(ImportancePill),
        new PropertyMetadata("", OnTextChanged));

    public static readonly DependencyProperty ToneProperty = DependencyProperty.Register(
        nameof(Tone), typeof(string), typeof(ImportancePill),
        new PropertyMetadata("Success", OnToneChanged));

    public ImportancePill()
    {
        InitializeComponent();
        Loaded += (_, _) =>
        {
            ApplyText();
            ApplyTone();
        };
    }

    public string Text
    {
        get => (string)GetValue(TextProperty);
        set => SetValue(TextProperty, value);
    }

    /// <summary>"Success", "Warning", "Medium", "Danger", "Critical" or "Quiet". Any other value shows as "Success".</summary>
    public string Tone
    {
        get => (string)GetValue(ToneProperty);
        set => SetValue(ToneProperty, value);
    }

    private static void OnTextChanged(DependencyObject d, DependencyPropertyChangedEventArgs e) =>
        ((ImportancePill)d).ApplyText();

    private static void OnToneChanged(DependencyObject d, DependencyPropertyChangedEventArgs e) =>
        ((ImportancePill)d).ApplyTone();

    private void ApplyText() => Label.Text = (Text ?? "").ToUpperInvariant();

    private void ApplyTone()
    {
        var state = Tone is "Warning" or "Medium" or "Danger" or "Critical" or "Quiet" ? Tone : "Success";
        VisualStateManager.GoToState(this, state, useTransitions: false);
    }
}
