using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Domain.Abstractions;

public interface IUpdateService
{
    Task<UpdateCheckResult> CheckAsync(CancellationToken cancellationToken = default);

    /// <summary>Downloads the installer, verifies it against the release's signed
    /// checksums and returns the local path. Throws <see cref="UpdateDownloadException"/>
    /// and leaves nothing on disk when the file cannot be verified.</summary>
    Task<string> DownloadVerifiedAsync(ReleaseInstaller installer, CancellationToken cancellationToken = default);
}
