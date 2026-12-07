using System.Text.Json;
using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Data.Audit;

/// <summary>
/// Decodes one output line of hardening-windows.ps1 -Json.
///
/// The script mixes human readable text with JSON event lines. The parser
/// ignores every line that is not a JSON object with an "event" field.
/// </summary>
public static class AuditJsonParser
{
    public static ParsedLine? ParseLine(string rawLine)
    {
        var line = rawLine.Trim();
        if (line.Length < 2 || line[0] != '{' || line[^1] != '}')
        {
            return null;
        }

        try
        {
            using var doc = JsonDocument.Parse(line);
            var root = doc.RootElement;
            if (root.ValueKind != JsonValueKind.Object ||
                !root.TryGetProperty("event", out var eventProp))
            {
                return null;
            }

            return eventProp.GetString() switch
            {
                "start" => new ParsedLine.Start(
                    GetInt(root, "moduleCount") ?? 0,
                    GetString(root, "os"),
                    GetString(root, "edition")),
                "result" => ParseResult(root),
                "applied" => GetString(root, "module") is { } applied
                    ? new ParsedLine.Applied(applied, GetChanged(root))
                    : null,
                "error" => new ParsedLine.Error(
                    GetString(root, "module") ?? "",
                    GetString(root, "message") ?? ""),
                "restorepoint" => new ParsedLine.RestorePoint(
                    string.Equals(GetString(root, "status"), "created", StringComparison.OrdinalIgnoreCase),
                    GetString(root, "message")),
                "summary" => new ParsedLine.Summary(
                    GetInt(root, "ok") ?? 0,
                    GetInt(root, "warn") ?? 0,
                    GetInt(root, "fail") ?? 0,
                    GetInt(root, "total") ?? 0,
                    GetString(root, "log")),
                _ => null,
            };
        }
        catch (JsonException)
        {
            return null;
        }
    }

    private static ParsedLine? ParseResult(JsonElement root)
    {
        var module = GetString(root, "module");
        var status = CheckStatusParser.Parse(GetString(root, "status"));
        if (module is null || status is null)
        {
            return null;
        }

        return new ParsedLine.Result(new SecurityCheckResult(
            ModuleName: module,
            Status: status.Value,
            Message: GetString(root, "message") ?? "",
            Group: ModuleCatalog.ByScriptName(module)?.Group));
    }

    private static string? GetString(JsonElement root, string name) =>
        root.TryGetProperty(name, out var p) && p.ValueKind == JsonValueKind.String
            ? p.GetString()
            : null;

    private static int? GetInt(JsonElement root, string name) =>
        root.TryGetProperty(name, out var p) && p.ValueKind == JsonValueKind.Number
            ? p.GetInt32()
            : null;

    /// <summary>
    /// The optional "changed" field of an applied event. A missing field reads as
    /// true, for script output that has no such field. PowerShell 5.1 can emit the
    /// value as a one-element array, so that form is accepted too.
    /// </summary>
    private static bool GetChanged(JsonElement root)
    {
        if (!root.TryGetProperty("changed", out var p))
        {
            return true;
        }

        return p.ValueKind switch
        {
            JsonValueKind.True => true,
            JsonValueKind.False => false,
            JsonValueKind.Array when p.GetArrayLength() == 1 =>
                p[0].ValueKind == JsonValueKind.True,
            _ => true,
        };
    }
}

/// <summary>Raw decoded line, mapped to Domain AuditEvents by the services.</summary>
public abstract record ParsedLine
{
    public sealed record Start(int ModuleCount, string? Os, string? Edition) : ParsedLine;
    public sealed record Result(SecurityCheckResult CheckResult) : ParsedLine;
    public sealed record Applied(string Module, bool Changed) : ParsedLine;
    public sealed record Error(string Module, string Message) : ParsedLine;
    public sealed record RestorePoint(bool Created, string? Message) : ParsedLine;
    public sealed record Summary(int Ok, int Warn, int Fail, int Total, string? LogPath) : ParsedLine;
}
