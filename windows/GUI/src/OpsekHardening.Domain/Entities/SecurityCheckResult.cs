namespace OpsekHardening.Domain.Entities;

/// <summary>
/// One check outcome from the hardening script, correlated back to the
/// catalog when the module name is known.
/// </summary>
public sealed record SecurityCheckResult(
    string ModuleName,
    CheckStatus Status,
    string Message,
    ModuleGroup? Group)
{
    public HardeningModule? Module => ModuleCatalog.ByScriptName(ModuleName);
}
