namespace OpsekHardening.Domain.Entities;

/// <summary>
/// Band of the 0 to 100 security score. It sets the gauge tint and the
/// headline text. Strong from 80, Fair from 50, Weak below 50, Unknown when
/// there is no audit yet.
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
