using Windows.Foundation;

namespace OpsekHardening.DesignSystem;

/// <summary>
/// Window-driven zoom, the same as OpsekUIScale in the macOS app.
/// At the design size (1240 x 860) the factor is 1.0. Larger windows grow
/// fonts and chrome together up to 1.6x so the UI stays readable.
/// </summary>
public static class OpsekUIScale
{
    public const double BaseWidth = 1240;
    public const double BaseHeight = 860;
    public const double BaselineBoost = 1.0;
    public const double MaxScale = 1.6;

    public static double Scale(Size size)
    {
        if (size.Width <= 0 || size.Height <= 0)
        {
            return BaselineBoost;
        }

        var proportional = Math.Min(
            size.Width / BaseWidth,
            size.Height / BaseHeight);
        return Math.Min(Math.Max(proportional, 1.0), MaxScale) * BaselineBoost;
    }
}
