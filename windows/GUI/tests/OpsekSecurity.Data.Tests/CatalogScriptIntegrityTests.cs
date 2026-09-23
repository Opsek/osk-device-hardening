using System.Text.RegularExpressions;
using OpsekSecurity.Data.PowerShell;
using OpsekSecurity.Domain.Entities;
using Xunit;

namespace OpsekSecurity.Data.Tests;

/// <summary>
/// Cross checks the GUI's ModuleCatalog against the real $Modules array
/// in windows/hardening-windows.ps1. The script is the audited source of
/// truth; the catalog must never drift from it.
/// </summary>
public partial class CatalogScriptIntegrityTests
{
    [GeneratedRegex(
        """Name\s*=\s*"(?<name>[^"]+)"\s*Alias\s*=\s*@\((?<aliases>[^)]*)\)""",
        RegexOptions.Singleline)]
    private static partial Regex ModuleEntryRegex();

    [GeneratedRegex("\"(?<alias>[^\"]+)\"")]
    private static partial Regex QuotedStringRegex();

    private static Dictionary<string, List<string>> ReadScriptModules()
    {
        var scriptPath = ScriptLocator.LocateHardeningScript();
        var text = File.ReadAllText(scriptPath);
        var start = text.IndexOf("$Modules = @(", StringComparison.Ordinal);
        Assert.True(start >= 0, "Could not find the $Modules array in the script.");

        var entries = new Dictionary<string, List<string>>(StringComparer.OrdinalIgnoreCase);
        foreach (Match match in ModuleEntryRegex().Matches(text[start..]))
        {
            var aliases = QuotedStringRegex()
                .Matches(match.Groups["aliases"].Value)
                .Select(m => m.Groups["alias"].Value)
                .ToList();
            entries[match.Groups["name"].Value] = aliases;
        }

        return entries;
    }

    [Fact]
    public void Catalog_ScriptNames_MatchScriptExactly()
    {
        var script = ReadScriptModules();
        var catalogNames = ModuleCatalog.All.Select(m => m.ScriptName).ToHashSet(StringComparer.OrdinalIgnoreCase);

        Assert.Equal(script.Keys.ToHashSet(StringComparer.OrdinalIgnoreCase), catalogNames);
    }

    [Fact]
    public void Catalog_Ids_AreValidScriptAliases()
    {
        var script = ReadScriptModules();

        foreach (var module in ModuleCatalog.All)
        {
            Assert.True(script.TryGetValue(module.ScriptName, out var aliases),
                $"Script has no module named '{module.ScriptName}'.");
            Assert.Contains(module.Id, aliases, StringComparer.OrdinalIgnoreCase);
        }
    }

    [Fact]
    public void Script_ModuleCount_MatchesCatalog()
    {
        Assert.Equal(ModuleCatalog.All.Count, ReadScriptModules().Count);
    }
}
