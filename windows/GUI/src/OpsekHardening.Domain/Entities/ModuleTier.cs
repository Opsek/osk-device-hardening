namespace OpsekHardening.Domain.Entities;

/// <summary>
/// Which preset a module belongs to. Recommended is the safe default;
/// StrictOnly modules accept breakage for maximum security and are only
/// part of the Strict preset.
/// </summary>
public enum ModuleTier
{
    Recommended,
    StrictOnly,
}
