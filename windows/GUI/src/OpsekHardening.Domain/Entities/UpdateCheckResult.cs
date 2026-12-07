namespace OpsekHardening.Domain.Entities;

/// <summary>Outcome of the on demand release check against GitHub.
/// <paramref name="NoReleasePublished"/> is true when the repository has no release yet.
/// <paramref name="ReleaseUrl"/> is the release page on github.com, built from the
/// configured repository and the tag. <paramref name="Installer"/> is null when the
/// release has no installer for this machine.</summary>
public sealed record UpdateCheckResult(
    string InstalledVersion,
    string LatestVersion,
    bool UpdateAvailable,
    Uri? ReleaseUrl,
    bool NoReleasePublished = false,
    ReleaseInstaller? Installer = null);

/// <summary>Installer asset of a release, with the release's <c>SHA256SUMS</c> and
/// <c>SHA256SUMS.sig</c> assets. <paramref name="Version"/> is the release version
/// taken from the tag. <paramref name="Name"/> is the installer name that version
/// allows. Either URL is null when the release does not publish it.</summary>
public sealed record ReleaseInstaller(
    string Version,
    string Name,
    Uri Url,
    Uri? ChecksumsUrl,
    Uri? SignatureUrl);
