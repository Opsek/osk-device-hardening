using CommunityToolkit.Mvvm.ComponentModel;
using OpsekSecurity.Domain.Entities;
using OpsekSecurity.Features.Shared;
using OpsekSecurity.Localization;

namespace OpsekSecurity.Features.Dashboard;

/// <summary>
/// One row of the results table: Check, Location (the script's own words),
/// Category and the Importance pill. Live rows are binary PASS / FAIL; once
/// the scan settles the pill promotes to the severity ladder.
/// </summary>
public sealed partial class CheckRowViewModel : ObservableObject
{
    public CheckRowViewModel(SecurityCheckResult result)
    {
        Status = result.Status;
        Title = ModuleCatalog.ByScriptName(result.ModuleName)?.Title ?? result.ModuleName;
        LocationText = result.Message;
        CategoryText = result.Group is { } g ? Labels.ForGroup(g).ToUpperInvariant() : "";
        if (Status == CheckStatus.Ok)
        {
            _importanceText = Loc.T("dashboard.pill.pass");
            _importanceTone = "Success";
        }
        else
        {
            _importanceText = Loc.T("dashboard.pill.fail");
            _importanceTone = "Warning";
        }
    }

    public CheckStatus Status { get; }

    public string Title { get; }

    public string LocationText { get; }

    public string CategoryText { get; }

    [ObservableProperty]
    private string _importanceText;

    [ObservableProperty]
    private string _importanceTone;

    /// <summary>After the scan settles, findings show their severity.</summary>
    public void PromoteToSeverity()
    {
        switch (Status)
        {
            case CheckStatus.Ok:
                ImportanceText = Loc.T("dashboard.pill.pass");
                ImportanceTone = "Success";
                break;
            case CheckStatus.Warn:
                ImportanceText = Loc.T("dashboard.pill.medium");
                ImportanceTone = "Medium";
                break;
            default:
                ImportanceText = Loc.T("dashboard.pill.high");
                ImportanceTone = "Danger";
                break;
        }
    }
}
