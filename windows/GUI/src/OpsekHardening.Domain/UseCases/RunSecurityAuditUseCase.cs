using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Domain.UseCases;

/// <summary>
/// Streams a full audit run. Thin by design: orchestration lives in the
/// service, presentation in the ViewModel; the use case is the seam the
/// tests and the DI graph hold on to.
/// </summary>
public sealed class RunSecurityAuditUseCase(ISecurityAuditService auditService)
{
    public IAsyncEnumerable<AuditEvent> Stream(CancellationToken cancellationToken = default) =>
        auditService.RunAuditAsync(cancellationToken);
}
