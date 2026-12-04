using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;

namespace OpsekHardening.DesignSystem.Controls;

/// <summary>Round module checkbox indicator.</summary>
public sealed partial class CheckDot : UserControl
{
    public static readonly DependencyProperty IsOnProperty = DependencyProperty.Register(
        nameof(IsOn), typeof(bool), typeof(CheckDot),
        new PropertyMetadata(false, OnIsOnChanged));

    public CheckDot()
    {
        InitializeComponent();
        Loaded += (_, _) => Apply();
        ActualThemeChanged += (_, _) => Apply();
    }

    public bool IsOn
    {
        get => (bool)GetValue(IsOnProperty);
        set => SetValue(IsOnProperty, value);
    }

    private static void OnIsOnChanged(DependencyObject d, DependencyPropertyChangedEventArgs e) =>
        ((CheckDot)d).Apply();

    private void Apply() =>
        VisualStateManager.GoToState(this, IsOn ? "On" : "Off", useTransitions: false);
}
