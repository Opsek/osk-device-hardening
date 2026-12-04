using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Domain.UseCases;

public sealed class CheckForUpdatesUseCase(IUpdateService updateService)
{
    public Task<UpdateCheckResult> ExecuteAsync(CancellationToken ct = default) =>
        updateService.CheckAsync(ct);
}
