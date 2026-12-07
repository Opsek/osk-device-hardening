namespace OpsekHardening.Domain.Entities;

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
    public int NotApplicableCount => Results.Count(r => r.Status == CheckStatus.NotApplicable);
    public int Total => Results.Count;

    /// <summary>Checks that count in the score: all but the not applicable ones.</summary>
    public int ScoredTotal => Total - NotApplicableCount;

    /// <summary>Share of passing checks, 0 to 100. Warn counts as half a pass.
    /// Not applicable checks are left out.</summary>
    public int Score => ScoredTotal == 0
        ? 0
        : (int)Math.Round(100.0 * (OkCount + (0.5 * WarnCount)) / ScoredTotal);

    public IReadOnlyList<CategoryBreakdown> CategoryBreakdowns =>
        Enum.GetValues<ModuleGroup>()
            .Select(g => new CategoryBreakdown(g, ResultsIn(g)))
            .ToList();

    /// <summary>Results for one group, in this order: failures, warnings, passes, not applicable.</summary>
    public IReadOnlyList<SecurityCheckResult> ResultsIn(ModuleGroup group) =>
        Results
            .Where(r => r.Group == group)
            .OrderBy(r => r.Status switch
            {
                CheckStatus.Fail => 0,
                CheckStatus.Warn => 1,
                CheckStatus.Ok => 2,
                _ => 3,
            })
            .ToList();
}

/// <summary>Per category slice of an audit, one tile of the dashboard board.
/// Not applicable checks are left out of the counts.</summary>
public sealed record CategoryBreakdown(ModuleGroup Group, IReadOnlyList<SecurityCheckResult> AllResults)
{
    public IReadOnlyList<SecurityCheckResult> Results { get; } =
        AllResults.Where(r => r.Status != CheckStatus.NotApplicable).ToList();

    public int OkCount => Results.Count(r => r.Status == CheckStatus.Ok);
    public int Total => Results.Count;
    public bool HasFailures => Results.Any(r => r.Status == CheckStatus.Fail);
    public bool HasWarnings => Results.Any(r => r.Status == CheckStatus.Warn);
}
