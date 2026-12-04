using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Domain.Abstractions;

/// <summary>
/// System Restore integration. Listing and creating restore points both
/// require elevation on Windows, so every method here may raise a UAC
/// prompt and must only run from an explicit user action.
/// </summary>
public interface IRestorePointService
{
    /// <exception cref="ElevationCancelledException">User dismissed the UAC prompt.</exception>
    Task<IReadOnlyList<RestorePoint>> ListAsync(CancellationToken cancellationToken = default);

    /// <summary>Lists restore points and reports whether System Restore is enabled on C:.</summary>
    Task<RestorePointInventory> ListWithProtectionAsync(CancellationToken cancellationToken = default);

    /// <summary>Creates a point. Returns null on success, otherwise the reason it was skipped
    /// (Windows throttles restore point creation, one per 24 hours by default).</summary>
    /// <exception cref="ElevationCancelledException">User dismissed the UAC prompt.</exception>
    Task<string?> CreateAsync(string description, CancellationToken cancellationToken = default);

    /// <summary>Opens the native System Restore wizard (rstrui.exe).</summary>
    Task OpenSystemRestoreUiAsync();

    /// <summary>True when System Restore is enabled on the system drive.</summary>
    Task<bool> IsProtectionEnabledAsync(CancellationToken cancellationToken = default);

    /// <summary>Turns on System Restore for C:. Returns null on success.</summary>
    Task<string?> EnableProtectionAsync(CancellationToken cancellationToken = default);

    /// <summary>Stages a restore to the given sequence number and schedules the
    /// required reboot. Returns null when both operations succeed.</summary>
    Task<string?> RestoreAsync(int sequenceNumber, CancellationToken cancellationToken = default);
}
