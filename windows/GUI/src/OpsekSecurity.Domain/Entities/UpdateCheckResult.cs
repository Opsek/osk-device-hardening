namespace OpsekSecurity.Domain.Entities;

/// <summary>Outcome of the on demand release check against GitHub.
/// <paramref name="NoReleasePublished"/> is true when the repository has no release yet.</summary>
public sealed record UpdateCheckResult(
    string InstalledVersion,
    string LatestVersion,
    bool UpdateAvailable,
    Uri? ReleaseUrl,
    bool NoReleasePublished = false);
