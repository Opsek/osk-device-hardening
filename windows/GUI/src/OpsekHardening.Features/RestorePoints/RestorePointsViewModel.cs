using System.Collections.ObjectModel;
using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using OpsekHardening.Domain;
using OpsekHardening.Domain.Entities;
using OpsekHardening.Domain.UseCases;
using OpsekHardening.Localization;

namespace OpsekHardening.Features.RestorePoints;

/// <summary>
/// Restore points screen. The app runs elevated, so the list refreshes
/// automatically whenever this tab is shown.
/// </summary>
public sealed partial class RestorePointsViewModel(ManageRestorePointsUseCase useCase) : ObservableObject
{
    public ObservableCollection<RestorePointRowViewModel> Points { get; } = [];

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(ShowEmptyState))]
    private bool _hasLoaded;

    [ObservableProperty]
    private bool _isBusy;

    /// <summary>True only while a point is being created, for the button label.</summary>
    [ObservableProperty]
    private bool _isCreating;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasStatusMessage))]
    private string? _statusMessage;

    /// <summary>True when the status message is an error, for the danger tint.</summary>
    [ObservableProperty]
    private bool _statusIsError;

    /// <summary>Large value of the LAST SAVED stat, such as "-", "now" or "12".</summary>
    [ObservableProperty]
    private string _lastSavedLabel = "-";

    /// <summary>Small unit next to it ("min ago", "h ago", "d ago").</summary>
    [ObservableProperty]
    private string _lastSavedUnit = "";

    [ObservableProperty]
    private string _countLabel = "-";

    /// <summary>Timeline head subtitle: "now · N restore point(s) behind it".</summary>
    [ObservableProperty]
    private string _behindLabel = "";

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(ShowEnableProtection))]
    private bool _protectionEnabled;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(ShowEnableProtection))]
    private bool _protectionKnown;

    public bool HasStatusMessage => StatusMessage is not null;

    public bool ShowEmptyState => HasLoaded && Points.Count == 0;

    public bool ShowEnableProtection => ProtectionKnown && !ProtectionEnabled;

    [RelayCommand]
    private async Task LoadAsync()
    {
        if (IsBusy)
        {
            return;
        }

        IsBusy = true;
        StatusMessage = null;
        StatusIsError = false;
        try
        {
            await LoadCoreAsync();
        }
        catch (ElevationCancelledException)
        {
            StatusMessage = Loc.T("dashboard.elevationCancelled");
            StatusIsError = true;
        }
        catch (Exception ex)
        {
            StatusMessage = ex.Message;
            StatusIsError = true;
        }
        finally
        {
            IsBusy = false;
        }
    }

    private async Task LoadCoreAsync()
    {
        var inventory = await useCase.ListWithProtectionAsync();
        Points.Clear();
        foreach (var point in inventory.Points)
        {
            Points.Add(new RestorePointRowViewModel(point));
        }

        HasLoaded = true;
        CountLabel = Points.Count.ToString();
        BehindLabel = string.Format(Loc.T("restore.behind"), Points.Count);
        var newest = inventory.Points.FirstOrDefault();
        if (newest is null)
        {
            LastSavedLabel = "-";
            LastSavedUnit = "";
        }
        else
        {
            (LastSavedLabel, LastSavedUnit) = FormatAge(newest.CreatedAt);
        }

        ProtectionEnabled = inventory.ProtectionEnabled;
        ProtectionKnown = true;
        if (StatusMessage is null && inventory.LastRestoreOutcome is { } outcome)
        {
            switch (outcome.Status)
            {
                case RestoreOperationStatus.Succeeded:
                    StatusMessage = Loc.T("restore.lastResult.success");
                    StatusIsError = false;
                    break;
                case RestoreOperationStatus.Failed:
                    StatusMessage = string.IsNullOrWhiteSpace(outcome.Detail)
                        ? Loc.T("restore.lastResult.failed")
                        : string.Format(Loc.T("restore.lastResult.failedDetail"), outcome.Detail);
                    StatusIsError = true;
                    break;
                case RestoreOperationStatus.Interrupted:
                    StatusMessage = Loc.T("restore.lastResult.interrupted");
                    StatusIsError = true;
                    break;
            }
        }
        OnPropertyChanged(nameof(ShowEmptyState));
    }

    private async Task RefreshProtectionAsync()
    {
        ProtectionEnabled = await useCase.IsProtectionEnabledAsync();
        ProtectionKnown = true;
    }

    [RelayCommand]
    private async Task CreatePointAsync()
    {
        if (IsBusy)
        {
            return;
        }

        IsBusy = true;
        IsCreating = true;
        StatusMessage = null;
        StatusIsError = false;
        try
        {
            if (!ProtectionKnown)
            {
                await RefreshProtectionAsync();
            }

            if (!ProtectionEnabled)
            {
                var enableFailure = await useCase.EnableProtectionAsync();
                if (enableFailure is not null)
                {
                    StatusMessage = enableFailure;
                    StatusIsError = true;
                    return;
                }

                ProtectionEnabled = true;
                ProtectionKnown = true;
            }

            var failure = await useCase.CreateAsync();
            if (failure is null)
            {
                StatusMessage = Loc.T("restore.created");
                StatusIsError = false;
                await LoadCoreAsync();
            }
            else
            {
                StatusMessage = failure;
                StatusIsError = true;
            }
        }
        catch (ElevationCancelledException)
        {
            StatusMessage = Loc.T("dashboard.elevationCancelled");
            StatusIsError = true;
        }
        catch (Exception ex)
        {
            StatusMessage = ex.Message;
            StatusIsError = true;
        }
        finally
        {
            IsCreating = false;
            IsBusy = false;
        }
    }

    [RelayCommand]
    private async Task EnableProtectionAsync()
    {
        if (IsBusy)
        {
            return;
        }

        IsBusy = true;
        StatusMessage = null;
        StatusIsError = false;
        try
        {
            var failure = await useCase.EnableProtectionAsync();
            if (failure is null)
            {
                await RefreshProtectionAsync();
                StatusMessage = Loc.T("restore.protectionEnabled");
                StatusIsError = false;
            }
            else
            {
                StatusMessage = failure;
                StatusIsError = true;
            }
        }
        catch (ElevationCancelledException)
        {
            StatusMessage = Loc.T("dashboard.elevationCancelled");
            StatusIsError = true;
        }
        catch (Exception ex)
        {
            StatusMessage = ex.Message;
            StatusIsError = true;
        }
        finally
        {
            IsBusy = false;
        }
    }

    public async Task RestoreConfirmedAsync(int sequenceNumber)
    {
        if (IsBusy)
        {
            return;
        }

        IsBusy = true;
        // Windows prepares the restore before the restart is scheduled, and
        // that can take a while. Tell the user at once.
        StatusMessage = Loc.T("restore.restoring");
        StatusIsError = false;
        try
        {
            var failure = await useCase.RestoreAsync(sequenceNumber);
            if (failure is null)
            {
                StatusMessage = Loc.T("restore.restoreStarted");
                StatusIsError = false;
            }
            else
            {
                StatusMessage = failure;
                StatusIsError = true;
            }
        }
        catch (ElevationCancelledException)
        {
            StatusMessage = Loc.T("dashboard.elevationCancelled");
            StatusIsError = true;
        }
        catch (Exception ex)
        {
            StatusMessage = ex.Message;
            StatusIsError = true;
        }
        finally
        {
            IsBusy = false;
        }
    }

    [RelayCommand]
    private async Task OpenWizardAsync()
    {
        try
        {
            await useCase.OpenRestoreWizardAsync();
        }
        catch (Exception ex)
        {
            StatusMessage = ex.Message;
        }
    }

    /// <summary>
    /// Splits the age into the large value and its small unit: "now" under a
    /// minute, then "12" and "min ago", and so on.
    /// </summary>
    private static (string Value, string Unit) FormatAge(DateTimeOffset createdAt)
    {
        var age = DateTimeOffset.Now - createdAt.ToLocalTime();
        if (age.TotalMinutes < 1)
        {
            return (Loc.T("restore.now"), "");
        }

        if (age.TotalHours < 1)
        {
            return (((int)age.TotalMinutes).ToString(), Loc.T("restore.unit.minutes"));
        }

        return age.TotalDays < 1
            ? (((int)age.TotalHours).ToString(), Loc.T("restore.unit.hours"))
            : (((int)age.TotalDays).ToString(), Loc.T("restore.unit.days"));
    }
}
