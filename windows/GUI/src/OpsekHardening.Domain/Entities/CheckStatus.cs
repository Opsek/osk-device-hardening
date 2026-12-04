namespace OpsekHardening.Domain.Entities;

/// <summary>
/// Result state of one hardening check, as reported by
/// windows/hardening-windows.ps1 ("OK" / "WARN" / "FAIL" / "NA").
/// </summary>
public enum CheckStatus
{
    Ok,
    Warn,
    Fail,

    /// <summary>The control does not exist on this Windows edition. Not scored.</summary>
    NotApplicable,
}

public static class CheckStatusParser
{
    /// <summary>Parses the script's literal status strings. Returns null for anything else.</summary>
    public static CheckStatus? Parse(string? raw) => raw?.Trim().ToUpperInvariant() switch
    {
        "OK" => CheckStatus.Ok,
        "WARN" => CheckStatus.Warn,
        "FAIL" => CheckStatus.Fail,
        "NA" or "N/A" => CheckStatus.NotApplicable,
        _ => null,
    };
}
