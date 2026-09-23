namespace OpsekSecurity.Domain.Entities;

/// <summary>
/// A Windows System Restore point, the platform's rollback safety net.
/// </summary>
public sealed record RestorePoint(
    int SequenceNumber,
    string Description,
    DateTimeOffset CreatedAt,
    RestorePointKind Kind)
{
    /// <summary>True when this point was created by the app.</summary>
    public bool IsOpsekPoint =>
        Description.StartsWith("Opsek", StringComparison.OrdinalIgnoreCase);
}

public sealed record RestorePointInventory(
    IReadOnlyList<RestorePoint> Points,
    bool ProtectionEnabled,
    RestoreOperationOutcome? LastRestoreOutcome = null);

public sealed record RestoreOperationOutcome(
    RestoreOperationStatus Status,
    string? Detail);

public enum RestoreOperationStatus
{
    Succeeded,
    Failed,
    Interrupted,
    Unknown,
}

public enum RestorePointKind
{
    ApplicationInstall,
    ApplicationUninstall,
    ModifySettings,
    CancelledOperation,
    DeviceDriverInstall,
    Unknown,
}
