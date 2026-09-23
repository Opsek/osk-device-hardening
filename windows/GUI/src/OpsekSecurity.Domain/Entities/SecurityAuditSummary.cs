namespace OpsekSecurity.Domain.Entities;

/// <summary>
/// Aggregate of one full audit run: per status counts, a 0 to 100 score
/// and per category breakdowns for the dashboard board.
/// </summary>
public sealed record SecurityAuditSummary(
    IReadOnlyList<SecurityCheckResult> Results,
    DateTimeOffset CompletedAt,
    string? LogPath)
{
    public int OkCount => Results.Count(r => r.Status == CheckStatus.Ok);
    public int WarnCount => Results.Count(r => r.Status == CheckStatus.Warn);
    public int FailCount => Results.Count(r => r.Status == CheckStatus.Fail);
    public int Total => Results.Count;

    /// <summary>Share of passing checks, 0 to 100. Warn counts as half a pass.</summary>
    public int Score => Total == 0
        ? 0
        : (int)Math.Round(100.0 * (OkCount + (0.5 * WarnCount)) / Total);

    public IReadOnlyList<CategoryBreakdown> CategoryBreakdowns =>
        Enum.GetValues<ModuleGroup>()
            .Select(g => new CategoryBreakdown(g, ResultsIn(g)))
            .ToList();

    /// <summary>Results for one group, failures surfaced first.</summary>
    public IReadOnlyList<SecurityCheckResult> ResultsIn(ModuleGroup group) =>
        Results
            .Where(r => r.Group == group)
            .OrderBy(r => r.Status == CheckStatus.Fail ? 0 : r.Status == CheckStatus.Warn ? 1 : 2)
            .ToList();
}

/// <summary>Per category slice of an audit, one tile of the dashboard board.</summary>
public sealed record CategoryBreakdown(ModuleGroup Group, IReadOnlyList<SecurityCheckResult> Results)
{
    public int OkCount => Results.Count(r => r.Status == CheckStatus.Ok);
    public int Total => Results.Count;
    public bool HasFailures => Results.Any(r => r.Status == CheckStatus.Fail);
    public bool HasWarnings => Results.Any(r => r.Status == CheckStatus.Warn);
}
