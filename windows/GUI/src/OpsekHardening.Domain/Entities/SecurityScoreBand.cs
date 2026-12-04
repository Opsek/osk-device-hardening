namespace OpsekHardening.Domain.Entities;

/// <summary>
/// Coarse band for the 0 to 100 security score; drives the gauge tint
/// and the headline copy. Strong at 80, fair from 50, weak below 50,
/// unknown when there is no audit yet.
/// </summary>
public enum SecurityScoreBand
{
    Unknown,
    Strong,
    Fair,
    Weak,
}

public static class SecurityScoreBandFactory
{
    /// <summary>Maps a nullable score to its band. Null means no audit yet.</summary>
    public static SecurityScoreBand FromScore(int? score) => score switch
    {
        null => SecurityScoreBand.Unknown,
        >= 80 => SecurityScoreBand.Strong,
        >= 50 => SecurityScoreBand.Fair,
        _ => SecurityScoreBand.Weak,
    };
}
