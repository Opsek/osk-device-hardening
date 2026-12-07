using System.Collections.Generic;
using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Media;

namespace OpsekHardening.DesignSystem;

/// <summary>
/// Resolves theme brushes against an element's ActualTheme.
/// Theme dictionaries live in merged ResourceDictionaries (see
/// OpsekTokens.xaml). Dark values are keyed "Default", not "Dark".
/// Application.Current.Resources[key] alone follows the process theme
/// and ignores RootGrid.RequestedTheme.
/// </summary>
public static class ThemeBrushes
{
    public static Brush Get(FrameworkElement element, string key)
    {
        foreach (var themeKey in ThemeKeysFor(element))
        {
            if (TryFindInTree(Application.Current.Resources, themeKey, key, out var brush))
            {
                return brush;
            }
        }

        if (Application.Current.Resources.TryGetValue(key, out var appValue)
            && appValue is Brush appBrush)
        {
            return appBrush;
        }

        return Transparent;
    }

    public static Brush Transparent { get; } = new SolidColorBrush(Colors.Transparent);

    private static IEnumerable<string> ThemeKeysFor(FrameworkElement element)
    {
        var actual = element.ActualTheme;
        if (actual == ElementTheme.Default)
        {
            actual = Application.Current.RequestedTheme == ApplicationTheme.Dark
                ? ElementTheme.Dark
                : ElementTheme.Light;
        }

        if (actual == ElementTheme.Light)
        {
            yield return "Light";
            yield break;
        }

        // WinUI stores the dark palette under "Default". "Dark" is accepted too.
        yield return "Default";
        yield return "Dark";
    }

    private static bool TryFindInTree(
        ResourceDictionary root,
        string themeKey,
        string brushKey,
        out Brush brush)
    {
        if (TryFromThemeDictionaries(root, themeKey, brushKey, out brush))
        {
            return true;
        }

        foreach (var merged in root.MergedDictionaries)
        {
            if (TryFindInTree(merged, themeKey, brushKey, out brush))
            {
                return true;
            }
        }

        brush = Transparent;
        return false;
    }

    private static bool TryFromThemeDictionaries(
        ResourceDictionary dictionary,
        string themeKey,
        string brushKey,
        out Brush brush)
    {
        brush = Transparent;
        if (!dictionary.ThemeDictionaries.TryGetValue(themeKey, out var themeObj)
            || themeObj is not ResourceDictionary themeDict)
        {
            return false;
        }

        if (themeDict.TryGetValue(brushKey, out var value) && value is Brush found)
        {
            brush = found;
            return true;
        }

        return false;
    }
}
