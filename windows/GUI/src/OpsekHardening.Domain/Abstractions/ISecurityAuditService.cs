using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Domain.Abstractions;

/// <summary>
/// Runs the hardening script in audit mode (read only) and streams
/// progress. Implementations run the script elevated. Callers start an audit
/// only from a user action: Run security check, or the rescan that follows
/// a completed apply.
/// </summary>
public interface ISecurityAuditService
{
    /// <exception cref="ElevationCancelledException">User dismissed the UAC prompt.</exception>
    IAsyncEnumerable<AuditEvent> RunAuditAsync(CancellationToken cancellationToken = default);
}
