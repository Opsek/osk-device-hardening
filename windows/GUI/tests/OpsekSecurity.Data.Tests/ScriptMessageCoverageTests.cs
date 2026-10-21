using System.Text.RegularExpressions;
using OpsekSecurity.Data.PowerShell;
using OpsekSecurity.Localization;
using Xunit;

namespace OpsekSecurity.Data.Tests;

/// <summary>
/// Cross checks the script.* string table entries against the messages the
/// Check-* functions of windows/hardening-windows.ps1 can return, so a new or
/// reworded script message cannot stay English in the results table unnoticed.
/// </summary>
public partial class ScriptMessageCoverageTests
{
    /// <summary>Stands in for every value the script inserts into a message.</summary>
    private const string Value = "VALUE";

    [GeneratedRegex(@"^function (?<name>Check-\w+)\s*\{(?<body>.*?)^\}", RegexOptions.Singleline | RegexOptions.Multiline)]
    private static partial Regex CheckFunctionRegex();

    // Where a Check-* function writes message text.
    [GeneratedRegex(@"Message\s*=\s*""(?<text>[^""]*)""")]
    private static partial Regex MessageRegex();

    [GeneratedRegex(@"\$statusList\s*\+=\s*""(?<text>[^""]*)""")]
    private static partial Regex StatusListRegex();

    [GeneratedRegex(@"\$msg\s*=\s*""(?<text>[^""]*)""\s*\+")]
    private static partial Regex ConcatenatedRegex();

    // The $fixMessage branches: a string literal alone on its line.
    [GeneratedRegex(@"^\s*""(?<text>[^""]*)""\s*$", RegexOptions.Multiline)]
    private static partial Regex BareStringRegex();

    [GeneratedRegex(@"\$editionLabel\s*=\s*if\s*\([^)]*\)\s*\{\s*""(?<a>[^""]*)""\s*\}\s*else\s*\{\s*""(?<b>[^""]*)""\s*\}")]
    private static partial Regex EditionLabelRegex();

    [GeneratedRegex(@"\$message\s*=\s*""(?<text>[^""]*)""")]
    private static partial Regex BaseMessageRegex();

    // $(...), ${...}, $name and $name.Property inside a PowerShell string.
    [GeneratedRegex(@"\$\((?:[^()]|\([^()]*\))*\)|\$\{[^}]*\}|\$[A-Za-z_]\w*(?:\.\w+)*")]
    private static partial Regex InterpolationRegex();

    private static List<(string Function, string Segment)> ScriptSegments()
    {
        var script = File.ReadAllText(ScriptLocator.LocateHardeningScript());
        var functions = CheckFunctionRegex().Matches(script);
        Assert.True(functions.Count >= 20, $"Found only {functions.Count} Check-* functions in the script.");

        var segments = new List<(string, string)>();
        foreach (Match function in functions)
        {
            var name = function.Groups["name"].Value;
            var body = function.Groups["body"].Value;
            var texts = new List<string>();
            texts.AddRange(MessageRegex().Matches(body).Select(m => m.Groups["text"].Value));
            texts.AddRange(StatusListRegex().Matches(body).Select(m => m.Groups["text"].Value));
            texts.AddRange(ConcatenatedRegex().Matches(body).Select(m => m.Groups["text"].Value + Value));
            texts.AddRange(BareStringRegex().Matches(body).Select(m => m.Groups["text"].Value));
            texts.AddRange(BaseMessageRegex().Matches(body).Select(m => m.Groups["text"].Value));
            foreach (Match label in EditionLabelRegex().Matches(body))
            {
                texts.Add(label.Groups["a"].Value);
                texts.Add(label.Groups["b"].Value);
            }

            foreach (var text in texts)
            {
                // The script joins separate findings with " | "; a part that is
                // only an inserted value (an earlier $message) is not text.
                foreach (var segment in InterpolationRegex().Replace(text, Value).Split(" | "))
                {
                    if (segment != Value)
                    {
                        segments.Add((name, segment));
                    }
                }
            }
        }

        return segments;
    }

    [Fact]
    public void EveryScriptMessage_HasATranslatableTemplate()
    {
        var missing = ScriptSegments()
            .Where(s => ScriptMessages.KeyFor(s.Segment) is null)
            .Select(s => $"{s.Function}: {s.Segment}")
            .ToList();

        Assert.True(missing.Count == 0,
            "Add a script.* entry to every string table for:\n" + string.Join("\n", missing));
    }

    [Fact]
    public void EveryTemplate_MatchesAScriptMessage()
    {
        var used = ScriptSegments()
            .Select(s => ScriptMessages.KeyFor(s.Segment))
            .OfType<string>()
            .ToHashSet(StringComparer.Ordinal);
        var stale = StringTables.English.Keys
            .Where(k => k.StartsWith("script.", StringComparison.Ordinal) && !used.Contains(k))
            .ToList();

        Assert.True(stale.Count == 0,
            "No script message matches these entries any more:\n" + string.Join("\n", stale));
    }
}
