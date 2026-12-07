namespace OpsekHardening.Domain.Entities;

/// <summary>
/// A Windows System Restore point, the platform's rollback safety net.
/// </summary>
public sealed record RestorePoint(
    int SequenceNumber,
    string Description,
    DateTimeOffset CreatedAt,
    RestorePointKind Kind)
{
    /// <summary>Description of the point the app creates before an apply.</summary>
    public const string BeforeHardeningDescription = "Opsek Hardening: before apply";

    /// <summary>Description of the point the user creates on the Restore points screen.</summary>
    public const string ManualDescription = "Opsek Hardening: manual point";

    /// <summary>Product name that starts the description of every point the app creates.</summary>
    private const string AppDescriptionPrefix = "Opsek Hardening";

    /// <summary>True when the app created this point. The prefix is the full product
    /// name, so a look-alike description such as "Opsektweak" does not match.</summary>
    public bool IsOpsekPoint =>
        Description.Trim().StartsWith(AppDescriptionPrefix, StringComparison.OrdinalIgnoreCase);

    /// <summary>True for the point the app created before an apply. Both kinds use
    /// the MODIFY_SETTINGS type, so only the description tells them apart. The
    /// description is trimmed because the WMI read path returns it as stored.</summary>
    public bool IsBeforeHardeningPoint =>
        string.Equals(Description.Trim(), BeforeHardeningDescription, StringComparison.OrdinalIgnoreCase);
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
