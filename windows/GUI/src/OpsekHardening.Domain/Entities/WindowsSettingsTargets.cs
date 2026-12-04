namespace OpsekHardening.Domain.Entities;

/// <summary>
/// Sentinel URIs for modules that need a custom Settings launch path.
/// The GUI resolves these instead of calling Launcher with a raw ms-settings link.
/// </summary>
public static class WindowsSettingsTargets
{
    /// <summary>
    /// Disk encryption: Home opens Privacy &amp; security; Pro opens BitLocker Control Panel.
    /// Raw <c>ms-settings:deviceencryption</c> falls back to Settings Home when the page is missing.
    /// </summary>
    public const string DiskEncryption = "opsek:disk-encryption-settings";
}
