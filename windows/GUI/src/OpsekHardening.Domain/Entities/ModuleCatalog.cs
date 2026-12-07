namespace OpsekHardening.Domain.Entities;

/// <summary>
/// Catalog of the 22 modules registered in windows/hardening-windows.ps1.
/// Ids and ScriptNames must match the script's Alias and Name fields
/// character for character: the GUI passes Id to -Module and correlates
/// JSON "module" events by ScriptName.
/// </summary>
public static class ModuleCatalog
{
    public static readonly IReadOnlyList<HardeningModule> All = new List<HardeningModule>
    {
        new(
            Id: "UAC",
            ScriptName: "User Account Control (Always Notify)",
            Title: "User Account Control",
            Summary: "Raises UAC to Always Notify so every elevation asks first.",
            Group: ModuleGroup.AccessControl,
            Tier: ModuleTier.Recommended),
        new(
            Id: "Firewall",
            ScriptName: "Windows Firewall",
            Title: "Windows Firewall",
            Summary: "Enables all firewall profiles and blocks inbound on Public.",
            Group: ModuleGroup.Network,
            Tier: ModuleTier.Recommended),
        new(
            Id: "ASLR",
            ScriptName: "ASLR Enforcement",
            Title: "ASLR enforcement",
            Summary: "Forces address space layout randomization system wide.",
            Group: ModuleGroup.SystemHardening,
            Tier: ModuleTier.Recommended),
        new(
            Id: "SEHOP",
            ScriptName: "SEHOP Enforcement",
            Title: "SEHOP enforcement",
            Summary: "Enables structured exception handler overwrite protection.",
            Group: ModuleGroup.SystemHardening,
            Tier: ModuleTier.Recommended),
        new(
            Id: "DefenderHealth",
            ScriptName: "Windows Defender Health",
            Title: "Defender health",
            Summary: "Verifies Microsoft Defender real time protection is active and current.",
            Group: ModuleGroup.SystemHardening,
            Tier: ModuleTier.Recommended),
        new(
            Id: "WindowsUpdate",
            ScriptName: "Windows Update Service",
            Title: "Windows Update service",
            Summary: "Keeps the update service enabled so patches keep flowing.",
            Group: ModuleGroup.SystemHardening,
            Tier: ModuleTier.Recommended),
        new(
            Id: "MemoryIntegrity",
            ScriptName: "Memory Integrity (HVCI)",
            Title: "Memory integrity (HVCI)",
            Summary: "Turns on hypervisor protected code integrity for kernel drivers.",
            Group: ModuleGroup.SystemHardening,
            Tier: ModuleTier.StrictOnly,
            EditionNote: "Needs virtualization support; incompatible drivers can block it."),
        new(
            Id: "CredentialGuard",
            ScriptName: "Credential Guard",
            Title: "Credential Guard",
            Summary: "Isolates domain credentials behind virtualization based security.",
            Group: ModuleGroup.AccessControl,
            Tier: ModuleTier.StrictOnly,
            EditionNote: "Windows Enterprise and Education only. Protects work (domain) accounts.",
            EnterpriseOnly: true),
        new(
            Id: "WordMacros",
            ScriptName: "Disable Office Word Macros (All Users)",
            Title: "Office Word macros",
            Summary: "Disables Word macros for every user to cut a common malware path.",
            Group: ModuleGroup.SystemHardening,
            Tier: ModuleTier.StrictOnly),
        new(
            Id: "ScreenTimeout",
            ScriptName: "Screen Timeout Policy (1 minute)",
            Title: "Screen timeout policy",
            Summary: "Sets the screen to turn off after one minute on battery and when plugged in.",
            Group: ModuleGroup.AccessControl,
            Tier: ModuleTier.StrictOnly),
        new(
            Id: "LSAProtection",
            ScriptName: "LSA Protection (RunAsPPL)",
            Title: "LSA protection",
            Summary: "Runs the local security authority as a protected process.",
            Group: ModuleGroup.AccessControl,
            Tier: ModuleTier.StrictOnly),
        new(
            Id: "SecureBoot",
            ScriptName: "Secure Boot",
            Title: "Secure Boot",
            Summary: "Verifies UEFI Secure Boot is on so boot code stays signed.",
            Group: ModuleGroup.SystemHardening,
            Tier: ModuleTier.Recommended,
            EditionNote: "Firmware setting; the script verifies it but cannot switch it on.",
            IsCheckOnly: true),
        new(
            Id: "SMBv1",
            ScriptName: "Disable SMBv1 Protocol",
            Title: "SMBv1 protocol",
            Summary: "Removes the legacy SMBv1 protocol exploited by WannaCry class worms.",
            Group: ModuleGroup.Network,
            Tier: ModuleTier.Recommended),
        new(
            Id: "OnlineAccounts",
            ScriptName: "Microsoft / Online Accounts Detection",
            Title: "Online accounts",
            Summary: "Detects Microsoft account sign ins that sync data off the device.",
            Group: ModuleGroup.Privacy,
            Tier: ModuleTier.Recommended,
            IsCheckOnly: true),
        new(
            Id: "PasswordOnWake",
            ScriptName: "Enforce Password on Wake / Resume",
            Title: "Password on wake",
            Summary: "Requires the password again when the machine wakes from sleep.",
            Group: ModuleGroup.AccessControl,
            Tier: ModuleTier.Recommended),
        new(
            Id: "FileExtensions",
            ScriptName: "Show File Extensions",
            Title: "File extensions",
            Summary: "Shows real file extensions so disguised executables stand out.",
            Group: ModuleGroup.Privacy,
            Tier: ModuleTier.Recommended),
        new(
            Id: "WindowsCopilot",
            ScriptName: "Disable Windows Copilot / AI Features",
            Title: "Windows Copilot and AI",
            Summary: "Disables Copilot and related AI features that send context to the cloud.",
            Group: ModuleGroup.Privacy,
            Tier: ModuleTier.Recommended),
        new(
            Id: "OneDrive",
            ScriptName: "OneDrive Removal / Disable",
            Title: "OneDrive",
            Summary: "Disables or removes OneDrive so files stay on the device.",
            Group: ModuleGroup.Privacy,
            Tier: ModuleTier.StrictOnly,
            EditionNote: "A System Restore does not install OneDrive again. Install it from Microsoft if you need it."),
        new(
            Id: "DiskEncryption",
            ScriptName: "Disk Encryption (BitLocker / Device Encryption)",
            Title: "Disk encryption",
            Summary: "Audits encryption on the system drive. Turn it on in Windows settings and keep the recovery key safe.",
            Group: ModuleGroup.SystemHardening,
            Tier: ModuleTier.Recommended,
            IsCheckOnly: true,
            EditionNote: "Home uses Device Encryption. Pro can manage BitLocker locally or with an online account.",
            SettingsUri: WindowsSettingsTargets.DiskEncryption,
            OffersMicrosoftDocs: true),
        new(
            Id: "BlockUSB",
            ScriptName: "Block USB Removable Device Installation",
            Title: "USB device installation",
            Summary: "Blocks installation of new USB removable devices.",
            Group: ModuleGroup.AccessControl,
            Tier: ModuleTier.StrictOnly),
        new(
            Id: "SecureDNS",
            ScriptName: "Set Secure DNS (9.9.9.9)",
            Title: "Secure DNS",
            Summary: "Points DNS at Quad9 (9.9.9.9) to filter known malicious domains.",
            Group: ModuleGroup.Network,
            Tier: ModuleTier.StrictOnly),
        new(
            Id: "CFA",
            ScriptName: "Controlled Folder Access (CFA)",
            Title: "Controlled folder access",
            Summary: "Stops untrusted apps from rewriting documents, a ransomware brake.",
            Group: ModuleGroup.SystemHardening,
            Tier: ModuleTier.StrictOnly),
    };

    private static readonly IReadOnlyDictionary<string, HardeningModule> ByScriptNameIndex =
        All.ToDictionary(m => m.ScriptName, StringComparer.OrdinalIgnoreCase);

    private static readonly IReadOnlyDictionary<string, HardeningModule> ByIdIndex =
        All.ToDictionary(m => m.Id, StringComparer.OrdinalIgnoreCase);

    public static HardeningModule? ByScriptName(string scriptName) =>
        ByScriptNameIndex.TryGetValue(scriptName, out var m) ? m : null;

    public static HardeningModule? ById(string id) =>
        ByIdIndex.TryGetValue(id, out var m) ? m : null;

    public static IReadOnlyList<HardeningModule> InGroup(ModuleGroup group) =>
        All.Where(m => m.Group == group).ToList();

    /// <summary>The safe default preset.</summary>
    public static IReadOnlyList<HardeningModule> RecommendedSelection =>
        All.Where(m => m.Tier == ModuleTier.Recommended).ToList();

    /// <summary>The full catalog, including modules that can break some features.</summary>
    public static IReadOnlyList<HardeningModule> StrictSelection => All;
}
