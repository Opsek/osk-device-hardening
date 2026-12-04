using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace OpsekHardening.DesignSystem.Controls;

/// <summary>Round preset radio indicator.</summary>
public sealed partial class RadioDot : UserControl
{
    public static readonly DependencyProperty IsOnProperty = DependencyProperty.Register(
        nameof(IsOn), typeof(bool), typeof(RadioDot),
        new PropertyMetadata(false, OnIsOnChanged));

    public RadioDot()
    {
        InitializeComponent();
        Loaded += (_, _) => Apply();
    }

    public bool IsOn
    {
        get => (bool)GetValue(IsOnProperty);
        set => SetValue(IsOnProperty, value);
    }

    private static void OnIsOnChanged(DependencyObject d, DependencyPropertyChangedEventArgs e) =>
        ((RadioDot)d).Apply();

    private void Apply() =>
        VisualStateManager.GoToState(this, IsOn ? "On" : "Off", useTransitions: false);
}
