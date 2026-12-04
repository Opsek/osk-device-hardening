using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace OpsekHardening.DesignSystem.Controls;

/// <summary>The GitHub octocat pictogram.</summary>
public sealed partial class GitHubMark : UserControl
{
    public GitHubMark()
    {
        InitializeComponent();
    }

    /// <summary>Lets the host tile recolor the mark with its label.</summary>
    public Brush MarkFill
    {
        get => Mark.Fill;
        set => Mark.Fill = value;
    }
}
