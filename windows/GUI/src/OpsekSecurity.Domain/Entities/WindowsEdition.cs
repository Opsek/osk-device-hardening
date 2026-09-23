using System;

namespace OpsekSecurity.Domain.Entities;

/// <summary>Windows edition helpers shared by the catalog and Settings launchers.</summary>
public static class WindowsEdition
{
    /// <summary>
    /// True for Windows Home SKUs (<c>Core</c>, <c>CoreSingleLanguage</c>, …).
    /// </summary>
    public static bool IsHome(string? editionId) =>
        !string.IsNullOrWhiteSpace(editionId) &&
        editionId.StartsWith("Core", StringComparison.OrdinalIgnoreCase);
}
