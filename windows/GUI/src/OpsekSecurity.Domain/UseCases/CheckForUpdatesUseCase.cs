using OpsekSecurity.Domain.Abstractions;
using OpsekSecurity.Domain.Entities;

namespace OpsekSecurity.Domain.UseCases;

public sealed class CheckForUpdatesUseCase(IUpdateService updateService)
{
    public Task<UpdateCheckResult> ExecuteAsync(CancellationToken ct = default) =>
        updateService.CheckAsync(ct);
}
