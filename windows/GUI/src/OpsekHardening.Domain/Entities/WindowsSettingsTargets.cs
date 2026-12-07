namespace OpsekHardening.Domain.Entities;

/// <summary>
/// Sentinel URIs for modules that need a custom Settings launch path.
/// The GUI resolves these instead of calling Launcher with a raw ms-settings link.
/// </summary>
public static class WindowsSettingsTargets
{
    /// <summary>
    /// Disk encryption. On Home, the app opens the Microsoft Support article. On Pro, it opens
    /// BitLocker Drive Encryption in Control Panel. A raw <c>ms-settings:deviceencryption</c>
    /// link falls back to the Settings home page when the page is missing.
    /// </summary>
    public const string DiskEncryption = "opsek:disk-encryption-settings";
}
