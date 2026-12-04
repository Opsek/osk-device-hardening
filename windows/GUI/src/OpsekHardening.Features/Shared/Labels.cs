using OpsekHardening.Domain.Entities;
using OpsekHardening.Localization;

namespace OpsekHardening.Features.Shared;

/// <summary>Mapping helpers between Domain values and display strings.</summary>
public static class Labels
{
    public static string ForGroup(ModuleGroup group) => Loc.T($"category.{group.Key()}");

    public static string ForStatus(CheckStatus status) => status switch
    {
        CheckStatus.Ok => Loc.T("status.ok"),
        CheckStatus.Warn => Loc.T("status.warn"),
        CheckStatus.Fail => Loc.T("status.fail"),
        CheckStatus.NotApplicable => Loc.T("status.na"),
        _ => "",
    };

    /// <summary>StatusBadge Kind string for a check status.</summary>
    public static string BadgeKind(CheckStatus status) => status switch
    {
        CheckStatus.Ok => "Pass",
        CheckStatus.Warn => "Warn",
        CheckStatus.Fail => "Fail",
        _ => "Neutral",
    };
}
