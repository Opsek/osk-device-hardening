using OpsekSecurity.Domain.Abstractions;
using OpsekSecurity.Domain.Entities;

namespace OpsekSecurity.Domain.UseCases;

/// <summary>Downloads a release installer and returns it only once it matches the
/// release's signed checksums. Runs from an explicit user click.</summary>
public sealed class DownloadVerifiedUpdateUseCase(IUpdateService updateService)
{
    public Task<string> ExecuteAsync(ReleaseInstaller installer, CancellationToken ct = default) =>
        updateService.DownloadVerifiedAsync(installer, ct);
}
