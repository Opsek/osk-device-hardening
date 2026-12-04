using System;

namespace OpsekHardening.Domain.Entities;

/// <summary>Windows edition helpers shared by the catalog and Settings launchers.</summary>
public static class WindowsEdition
{
    /// <summary>
    /// True for Windows Home SKUs (<c>Core</c>, <c>CoreSingleLanguage</c>, …).
    /// </summary>
    public static bool IsHome(string? editionId) =>
        !string.IsNullOrWhiteSpace(editionId) &&
        editionId.StartsWith("Core", StringComparison.OrdinalIgnoreCase);

    /// <summary>
    /// True for the editions where Microsoft supports Credential Guard:
    /// Enterprise, Education and their IoT / multi-session variants, and
    /// Windows Server (every Server* edition ID, as the script's ProductType
    /// check allows). Pro, Pro Education, SE and Home are not supported. An
    /// unknown or missing edition counts as not supported: the module stays
    /// hidden rather than promising a control the device cannot apply.
    /// </summary>
    public static bool IsEnterpriseOrEducation(string? editionId) =>
        !string.IsNullOrWhiteSpace(editionId) &&
        (editionId.StartsWith("Enterprise", StringComparison.OrdinalIgnoreCase) ||
        editionId.StartsWith("Education", StringComparison.OrdinalIgnoreCase) ||
        editionId.StartsWith("IoTEnterprise", StringComparison.OrdinalIgnoreCase) ||
        editionId.StartsWith("Server", StringComparison.OrdinalIgnoreCase));
}
