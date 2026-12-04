using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Domain.Abstractions;

/// <summary>
/// Runs the hardening script in audit mode (read only) and streams
/// progress. Implementations must elevate through UAC and must never be
/// invoked without an explicit user action.
/// </summary>
public interface ISecurityAuditService
{
    /// <exception cref="ElevationCancelledException">User dismissed the UAC prompt.</exception>
    IAsyncEnumerable<AuditEvent> RunAuditAsync(CancellationToken cancellationToken = default);
}
