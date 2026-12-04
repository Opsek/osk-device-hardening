using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Domain.UseCases;

public sealed class ApplyModulesUseCase(IHardeningApplyService applyService)
{
    public IAsyncEnumerable<AuditEvent> Stream(
        IReadOnlyList<HardeningModule> modules,
        bool createRestorePoint,
        bool dryRun = false,
        CancellationToken cancellationToken = default)
    {
        if (modules.Count == 0)
        {
            throw new ArgumentException("At least one module is required.", nameof(modules));
        }

        return applyService.ApplyAsync(modules, createRestorePoint, dryRun, cancellationToken);
    }
}
