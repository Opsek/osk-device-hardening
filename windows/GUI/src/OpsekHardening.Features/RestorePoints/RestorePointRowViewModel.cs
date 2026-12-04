using System.Globalization;
using OpsekHardening.Domain.Entities;
using OpsekHardening.Localization;

namespace OpsekHardening.Features.RestorePoints;

/// <summary>One node of the restore point timeline.</summary>
public sealed class RestorePointRowViewModel(RestorePoint point)
{
    public int SequenceNumber { get; } = point.SequenceNumber;

    public string RestoreLabel { get; } = Loc.T("restore.restoreToPoint");

    /// <summary>Row title: friendly creation date with a capital month.</summary>
    public string Title { get; } = FormatTitle(point.CreatedAt);

    /// <summary>Mono meta: sequence and description.</summary>
    public string MetaLine { get; } = $"#{point.SequenceNumber} \u00b7 {point.Description}";

    public bool IsOpsekPoint { get; } = point.IsOpsekPoint;

    /// <summary>Kind chip text. Manual and before hardening points share the
    /// restore point type, so the description decides.</summary>
    public string ChipText { get; } = point.IsOpsekPoint
        ? point.IsBeforeHardeningPoint
            ? Loc.T("restore.chip.beforeHardening")
            : Loc.T("restore.chip.manual")
        : Loc.T("restore.chip.windows");

    /// <summary>Warning tone for pre hardening points, quiet otherwise.</summary>
    public string ChipTone { get; } = point.IsBeforeHardeningPoint ? "Warning" : "Quiet";

    private static string FormatTitle(DateTimeOffset createdAt)
    {
        var culture = Loc.Culture;
        var pattern = Loc.EffectiveLanguage switch
        {
            AppLanguage.French => "d MMM yyyy 'à' HH:mm",
            AppLanguage.Spanish => "d MMM yyyy 'a las' HH:mm",
            AppLanguage.Portuguese => "d MMM yyyy 'às' HH:mm",
            AppLanguage.German => "d. MMM yyyy, HH:mm",
            _ => "MMM d, yyyy 'at' h:mm tt",
        };
        var raw = createdAt.ToLocalTime().ToString(pattern, culture);
        if (string.IsNullOrEmpty(raw))
        {
            return raw;
        }

        return char.ToUpper(raw[0], culture) + raw[1..];
    }
}
