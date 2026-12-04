namespace OpsekHardening.Domain.Entities;

/// <summary>
/// Display grouping for hardening modules. Order of declaration is the
/// fixed display order.
/// </summary>
public enum ModuleGroup
{
    AccessControl,
    SystemHardening,
    Network,
    Privacy,
}

public static class ModuleGroupExtensions
{
    public static int Ordinal(this ModuleGroup group) => (int)group;

    /// <summary>Stable key used for logging and settings, never shown to the user.</summary>
    public static string Key(this ModuleGroup group) => group switch
    {
        ModuleGroup.AccessControl => "access_control",
        ModuleGroup.SystemHardening => "system_hardening",
        ModuleGroup.Network => "network",
        ModuleGroup.Privacy => "privacy",
        _ => "unknown",
    };
}
