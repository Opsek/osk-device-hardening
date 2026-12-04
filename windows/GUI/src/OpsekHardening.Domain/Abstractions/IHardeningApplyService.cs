using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Domain.Abstractions;

/// <summary>
/// Applies a set of hardening modules in one elevated session (a single
/// UAC prompt for the whole batch), optionally creating a System Restore
/// point first.
/// </summary>
public interface IHardeningApplyService
{
    /// <exception cref="ElevationCancelledException">User dismissed the UAC prompt.</exception>
    /// <param name="dryRun">Check the selected modules without changing anything.</param>
    IAsyncEnumerable<AuditEvent> ApplyAsync(
        IReadOnlyList<HardeningModule> modules,
        bool createRestorePoint,
        bool dryRun = false,
        CancellationToken cancellationToken = default);
}
