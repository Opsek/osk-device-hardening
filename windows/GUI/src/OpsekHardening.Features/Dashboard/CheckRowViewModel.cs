using CommunityToolkit.Mvvm.ComponentModel;
using OpsekHardening.Domain.Entities;
using OpsekHardening.Features.Shared;
using OpsekHardening.Localization;

namespace OpsekHardening.Features.Dashboard;

/// <summary>
/// One row of the results table: Check, Result (the script's own words, in
/// the app language when ScriptMessages knows them), Category and the
/// Importance pill. Live rows are binary PASS / FAIL; once
/// the scan settles the pill promotes to the severity ladder. Not applicable
/// rows show a quiet N/A pill and are not scored.
/// </summary>
public sealed partial class CheckRowViewModel : ObservableObject
{
    public CheckRowViewModel(SecurityCheckResult result)
    {
        Status = result.Status;
        Title = ModuleText.TitleForScriptName(result.ModuleName);
        LocationText = ScriptMessages.Localize(result.Message);
        CategoryText = result.Group is { } g ? Labels.ForGroup(g).ToUpperInvariant() : "";
        if (Status == CheckStatus.NotApplicable)
        {
            _importanceText = Loc.T("dashboard.pill.na");
            _importanceTone = "Quiet";
        }
        else if (Status == CheckStatus.Ok)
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
            case CheckStatus.NotApplicable:
                ImportanceText = Loc.T("dashboard.pill.na");
                ImportanceTone = "Quiet";
                break;
            default:
                ImportanceText = Loc.T("dashboard.pill.high");
                ImportanceTone = "Danger";
                break;
        }
    }
}
