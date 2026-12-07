using System.Globalization;
using System.Text.RegularExpressions;

namespace OpsekHardening.Localization;

/// <summary>
/// Translates the result messages of hardening-windows.ps1, which the script
/// writes in English only. The string tables hold one script.* entry per
/// message. Its English value is the script's text with {0}, {1}… where the
/// script inserts a value, so the English tables are the patterns: a message
/// that matches one is shown in the active language with the same values.
/// A message that matches none stays English, so a new script message never
/// breaks the results table.
/// </summary>
public static class ScriptMessages
{
    private const string KeyPrefix = "script.";

    /// <summary>The script joins separate findings of one check with this.</summary>
    private const string Separator = " | ";

    private static readonly Lazy<TemplateSet> English = new(() => TemplateSet.From(StringTables.English));

    /// <summary>The message in the app language.</summary>
    public static string Localize(string message) => Localize(message, Loc.T);

    /// <summary>The message with each matched template translated by <paramref name="translate"/> (key to text).</summary>
    public static string Localize(string message, Func<string, string> translate)
    {
        if (string.IsNullOrEmpty(message))
        {
            return message;
        }

        var segments = message.Split(Separator);
        for (var i = 0; i < segments.Length; i++)
        {
            segments[i] = LocalizeSegment(segments[i], translate);
        }

        return string.Join(Separator, segments);
    }

    /// <summary>The script.* key whose English text matches one segment of a message, or null.</summary>
    public static string? KeyFor(string segment) =>
        English.Value.Literals.TryGetValue(segment, out var key)
            ? key
            : English.Value.Patterns.FirstOrDefault(p => p.Regex.IsMatch(segment))?.Key;

    private static string LocalizeSegment(string segment, Func<string, string> translate)
    {
        var templates = English.Value;
        if (templates.Literals.TryGetValue(segment, out var literalKey))
        {
            return translate(literalKey);
        }

        foreach (var pattern in templates.Patterns)
        {
            var match = pattern.Regex.Match(segment);
            if (!match.Success)
            {
                continue;
            }

            var values = new object[pattern.Placeholders];
            for (var n = 0; n < values.Length; n++)
            {
                // A value that is itself a whole script message (a fix hint, the
                // Home encryption label) is translated too. Anything else, such
                // as error text, numbers or Windows names, stays as written.
                var value = match.Groups[$"p{n}"].Value;
                values[n] = templates.Literals.TryGetValue(value, out var innerKey) ? translate(innerKey) : value;
            }

            try
            {
                return string.Format(CultureInfo.InvariantCulture, translate(pattern.Key), values);
            }
            catch (FormatException)
            {
                // A broken translation must not break the table: keep the English.
                return segment;
            }
        }

        return segment;
    }

    private sealed record Pattern(string Key, Regex Regex, int Placeholders, int LiteralLength);

    private sealed class TemplateSet
    {
        private static readonly Regex PlaceholderRegex = new(@"\{(\d+)\}", RegexOptions.CultureInvariant);

        public Dictionary<string, string> Literals { get; } = new(StringComparer.Ordinal);

        public List<Pattern> Patterns { get; } = [];

        public static TemplateSet From(IReadOnlyDictionary<string, string> english)
        {
            var set = new TemplateSet();
            foreach (var (key, text) in english)
            {
                if (!key.StartsWith(KeyPrefix, StringComparison.Ordinal))
                {
                    continue;
                }

                var placeholders = PlaceholderRegex.Matches(text);
                if (placeholders.Count == 0)
                {
                    set.Literals[text] = key;
                    continue;
                }

                // The literal text is escaped and each {n} becomes a lazy named
                // group. The anchors on both ends make a template match only a
                // whole segment.
                var regex = "^" + string.Concat(PlaceholderRegex.Split(text).Select((part, i) =>
                    i % 2 == 1 ? $"(?<p{part}>.*?)" : Regex.Escape(part))) + "$";
                var count = placeholders.Max(m => int.Parse(m.Groups[1].Value, CultureInfo.InvariantCulture)) + 1;
                var literalLength = PlaceholderRegex.Replace(text, "").Length;
                set.Patterns.Add(new Pattern(
                    key,
                    new Regex(regex, RegexOptions.CultureInvariant | RegexOptions.Singleline),
                    count,
                    literalLength));
            }

            // The most specific template first, so "Unable to verify SEHOP
            // status: {0}" never wins over a longer one it also matches.
            set.Patterns.Sort((a, b) => b.LiteralLength.CompareTo(a.LiteralLength));
            return set;
        }
    }
}
