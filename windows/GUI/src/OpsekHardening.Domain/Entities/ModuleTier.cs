namespace OpsekHardening.Domain.Entities;

/// <summary>
/// Which preset a module belongs to. Recommended is the safe default.
/// StrictOnly modules can break some features, and only the Strict preset
/// includes them.
/// </summary>
public enum ModuleTier
{
    Recommended,
    StrictOnly,
}
