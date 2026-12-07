using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Domain.UseCases;

/// <summary>
/// Streams a full audit run. The class only forwards to
/// <see cref="ISecurityAuditService"/>: the service runs the audit and the
/// view model shows it. Tests and AppDependencyContainer pass the service in
/// through this class.
/// </summary>
public sealed class RunSecurityAuditUseCase(ISecurityAuditService auditService)
{
    public IAsyncEnumerable<AuditEvent> Stream(CancellationToken cancellationToken = default) =>
        auditService.RunAuditAsync(cancellationToken);
}
