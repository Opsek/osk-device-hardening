namespace OpsekSecurity.Domain.Entities;

/// <summary>Outcome of the on demand release check against GitHub.</summary>
public sealed record UpdateCheckResult(
    string InstalledVersion,
    string LatestVersion,
    bool UpdateAvailable,
    Uri? ReleaseUrl);
