using OpsekHardening.Domain.Entities;
using OpsekHardening.Localization;

namespace OpsekHardening.Features.Shared;

/// <summary>
/// Localized module copy. The catalog holds the English text; the string
/// tables hold the other languages under module.{Id}.title / .summary / .note.
/// </summary>
public static class ModuleText
{
    public static string Title(HardeningModule module) =>
        Loc.TOr($"module.{module.Id}.title", module.Title);

    public static string Summary(HardeningModule module) =>
        Loc.TOr($"module.{module.Id}.summary", module.Summary);

    public static string? EditionNote(HardeningModule module) =>
        module.EditionNote is null ? null : Loc.TOr($"module.{module.Id}.note", module.EditionNote);

    /// <summary>Title for a script module name, or the name itself when it is not in the catalog.</summary>
    public static string TitleForScriptName(string scriptName) =>
        ModuleCatalog.ByScriptName(scriptName) is { } module ? Title(module) : scriptName;
}
