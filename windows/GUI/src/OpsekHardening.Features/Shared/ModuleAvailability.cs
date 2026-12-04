using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Features.Shared;

/// <summary>
/// Whether a module can run on this device. Enterprise only controls
/// (Credential Guard) are not available on Home and Pro, so the presets
/// skip them and the Modules screen shows them as not available.
/// </summary>
public static class ModuleAvailability
{
    private static readonly Lazy<string> EditionId = new(DiskEncryptionSettingsLauncher.ReadEditionId);

    public static bool IsAvailable(HardeningModule module) =>
        !module.EnterpriseOnly || WindowsEdition.IsEnterpriseOrEducation(EditionId.Value);

    /// <summary>True when an apply can change the module on this device.</summary>
    public static bool CanApply(HardeningModule module) =>
        !module.IsCheckOnly && IsAvailable(module);
}
