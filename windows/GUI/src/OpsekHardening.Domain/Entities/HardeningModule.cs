namespace OpsekHardening.Domain.Entities;

/// <summary>
/// One entry of the $Modules array in windows/hardening-windows.ps1.
/// The script stays the audited source of truth; this type only carries
/// the metadata the GUI needs to select, run and present a module.
/// </summary>
/// <param name="Id">Primary alias, passed to the script as -Module.</param>
/// <param name="ScriptName">Exact Name in $Modules; JSON "module" field matches it.</param>
/// <param name="Title">Short UI title.</param>
/// <param name="Summary">One-line explanation of what the module protects.</param>
/// <param name="Group">Display category.</param>
/// <param name="Tier">Preset membership.</param>
/// <param name="IsCheckOnly">True when the script can verify but not remediate.</param>
/// <param name="EditionNote">Optional caveat about Windows editions or firmware.</param>
/// <param name="SettingsUri">Optional native Windows settings page for manual remediation.</param>
/// <param name="OffersMicrosoftDocs">True when the GUI should offer a localized Microsoft Support link.</param>
/// <param name="EnterpriseOnly">True when Windows supports the control only on Enterprise and Education.</param>
public sealed record HardeningModule(
    string Id,
    string ScriptName,
    string Title,
    string Summary,
    ModuleGroup Group,
    ModuleTier Tier,
    bool IsCheckOnly = false,
    string? EditionNote = null,
    string? SettingsUri = null,
    bool OffersMicrosoftDocs = false,
    bool EnterpriseOnly = false);
