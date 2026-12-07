using System;
using System.Collections.Generic;
using System.Linq;
using CommunityToolkit.Mvvm.ComponentModel;
using OpsekHardening.Domain;
using OpsekHardening.Domain.Entities;
using OpsekHardening.Domain.UseCases;
using OpsekHardening.Localization;

namespace OpsekHardening.Features.Shared;

/// <summary>
/// Runs one elevated apply pass and exposes its live state: progress,
/// restore point notice, completion and error. The Dashboard and the Modules
/// screen both use this class, so they drive the same apply flow. A System
/// Restore point is the rollback safety net, created first when requested.
/// </summary>
public sealed partial class HardeningApplyEngine : ObservableObject
{
    private readonly ApplyModulesUseCase _applyModules;

    public HardeningApplyEngine(ApplyModulesUseCase applyModules)
    {
        _applyModules = applyModules;
    }

    [ObservableProperty]
    private bool _isApplying;

    [ObservableProperty]
    private double _progress;

    [ObservableProperty]
    private string _progressLabel = "";

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasRestorePointNotice))]
    private string? _restorePointNotice;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasCompletionMessage))]
    private string? _completionMessage;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(HasError))]
    private string? _error;

    public bool HasRestorePointNotice => RestorePointNotice is not null;

    public bool HasCompletionMessage => CompletionMessage is not null;

    public bool HasError => Error is not null;

    /// <summary>Settled outcome of the last run, driving the result modal.</summary>
    [ObservableProperty]
    private ApplyRunResult? _lastRun;

    /// <summary>
    /// Applies the given modules in one elevated session. <paramref name="profileName"/>
    /// is the human label used in the completion message. You can call it again
    /// once a run has finished. A call while a run is in progress is ignored.
    /// </summary>
    public async Task RunAsync(
        string profileName,
        IReadOnlyList<HardeningModule> modules,
        bool createRestorePoint,
        bool dryRun = false)
    {
        if (IsApplying || modules.Count == 0)
        {
            return;
        }

        IsApplying = true;
        Error = null;
        CompletionMessage = null;
        RestorePointNotice = null;
        LastRun = null;
        Progress = 0;
        ProgressLabel = "";

        var completed = 0;
        var applied = 0;
        var appliedIds = new List<string>();
        var failedSteps = new List<ApplyFailedStep>();
        var log = new List<string>();
        bool? restorePointCreated = null;
        string? logPath = null;

        try
        {
            await foreach (var evt in _applyModules.Stream(modules, createRestorePoint, dryRun))
            {
                switch (evt)
                {
                    case AuditEvent.RestorePointResult rp:
                        restorePointCreated = rp.Created;
                        RestorePointNotice = rp.Created
                            ? Loc.T("modules.restorePromise")
                            : rp.Detail;
                        log.Add(rp.Created
                            ? "Restore point: created"
                            : $"Restore point: skipped ({rp.Detail})");
                        break;

                    case AuditEvent.Row row:
                        completed++;
                        Progress = (double)completed / modules.Count;
                        // "45%  (3 of 7 steps)"
                        ProgressLabel = string.Format(
                            Loc.T("modules.progressSteps"),
                            (int)Math.Round(Progress * 100), completed, modules.Count);
                        log.Add($"{StatusWord(row.Result.Status)}  {ModuleText.TitleForScriptName(row.Result.ModuleName)}: {row.Result.Message}");
                        break;

                    case AuditEvent.Applied appliedEvt:
                        if (appliedEvt.Changed)
                        {
                            applied++;
                            appliedIds.Add(appliedEvt.ModuleName);
                            log.Add($"Applied  {appliedEvt.ModuleName}");
                        }
                        else
                        {
                            log.Add($"Unchanged  {appliedEvt.ModuleName}");
                        }
                        break;

                    case AuditEvent.ModuleError err:
                        completed++;
                        Progress = (double)completed / modules.Count;
                        failedSteps.Add(new ApplyFailedStep(err.ModuleName, err.Message));
                        log.Add($"Error  {err.ModuleName}: {err.Message}");
                        break;

                    case AuditEvent.Finished finished:
                        Progress = 1;
                        logPath = finished.Summary.LogPath;
                        break;
                }
            }

            if (dryRun)
            {
                CompletionMessage = null;
            }
            else
            {
                // The shell starts a new scan after every real apply, so the
                // message does not ask the user to run one.
                CompletionMessage = string.Format(
                    Loc.T(modules.Count == 1 ? "modules.completionOne" : "modules.completion"),
                    profileName, applied, modules.Count, DateTime.Now.ToString("t", Loc.Culture));
            }

            LastRun = new ApplyRunResult(
                profileName,
                dryRun,
                modules.Count,
                applied,
                restorePointCreated,
                appliedIds,
                failedSteps,
                string.Join("\n", log),
                logPath);
        }
        catch (ElevationCancelledException)
        {
            Error = Loc.T("dashboard.applyCancelled");
        }
        catch (Exception ex)
        {
            Error = ex.Message;
        }
        finally
        {
            IsApplying = false;
            ProgressLabel = "";
        }
    }

    private static string StatusWord(CheckStatus status) => status switch
    {
        CheckStatus.Ok => "Pass",
        CheckStatus.Warn => "Warn",
        CheckStatus.NotApplicable => "N/A",
        _ => "Fail",
    };
}

/// <summary>One step that errored during an apply run.</summary>
public sealed record ApplyFailedStep(string ModuleName, string Message);

/// <summary>
/// Settled outcome of one apply or preview run: the facts card, the failed
/// steps and the technical transcript of the result modal.
/// </summary>
public sealed record ApplyRunResult(
    string ProfileName,
    bool WasDryRun,
    int ModuleCount,
    int AppliedCount,
    bool? RestorePointCreated,
    IReadOnlyList<string> AppliedModuleNames,
    IReadOnlyList<ApplyFailedStep> FailedSteps,
    string LogText,
    string? LogPath = null)
{
    public bool HasFailedSteps => FailedSteps.Count > 0;
}
