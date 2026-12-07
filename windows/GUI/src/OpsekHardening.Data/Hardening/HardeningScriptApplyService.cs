using System.Runtime.CompilerServices;
using System.Text;
using OpsekHardening.Data.Audit;
using OpsekHardening.Data.PowerShell;
using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Data.Hardening;

/// <summary>
/// Applies the selected modules in one elevated session. The wrapper script
/// can create a System Restore point first. It then runs
/// hardening-windows.ps1 -Harden -Module &lt;alias&gt; once per selected
/// module, or -Audit instead of -Harden for a preview.
///
/// The service drops the start and summary lines of each run. It emits its
/// own Started first and one Finished with the totals at the end.
/// </summary>
public sealed class HardeningScriptApplyService : IHardeningApplyService
{
    private readonly Func<HardeningScript> _scriptProvider;

    public HardeningScriptApplyService(Func<HardeningScript>? scriptProvider = null)
    {
        _scriptProvider = scriptProvider ?? ScriptLocator.ReadHardeningScript;
    }

    public async IAsyncEnumerable<AuditEvent> ApplyAsync(
        IReadOnlyList<HardeningModule> modules,
        bool createRestorePoint,
        bool dryRun = false,
        [EnumeratorCancellation] CancellationToken cancellationToken = default)
    {
        var body = BuildBody(_scriptProvider(), modules, createRestorePoint, dryRun);

        var rows = new List<SecurityCheckResult>();
        string? logPath = null;

        await using var session = ElevatedPowerShellSession.Start(body);

        yield return new AuditEvent.Started(modules.Count, null, null);

        await foreach (var line in session.ReadLinesAsync(cancellationToken))
        {
            switch (AuditJsonParser.ParseLine(line))
            {
                case ParsedLine.RestorePoint rp:
                    yield return new AuditEvent.RestorePointResult(rp.Created, rp.Message);
                    break;
                case ParsedLine.Result result:
                    rows.Add(result.CheckResult);
                    yield return new AuditEvent.Row(result.CheckResult);
                    break;
                case ParsedLine.Applied applied:
                    yield return new AuditEvent.Applied(applied.Module, applied.Changed);
                    break;
                case ParsedLine.Error error:
                    yield return new AuditEvent.ModuleError(error.Module, error.Message);
                    break;
                case ParsedLine.Summary summary:
                    logPath ??= summary.LogPath;
                    break;
            }
        }

        // ReadLinesAsync drains the output and then waits, so the elevated child
        // has exited here. No rows means the run failed without a result: the
        // wrapper was blocked, the script path was wrong or a check aborted it.
        // Report that as an error with the exit code, never as a successful
        // apply. The audit service has the same check.
        if (rows.Count == 0)
        {
            var exitCode = session.ExitCode;
            throw new InvalidOperationException(exitCode != 0
                ? $"The hardening script produced no results (exit code {exitCode}). It may have been blocked, aborted, or failed to start."
                : "The hardening script produced no results. It may have been blocked or failed to start.");
        }

        yield return new AuditEvent.Finished(
            new SecurityAuditSummary(rows, DateTimeOffset.Now, logPath));
    }

    internal static string BuildBody(
        HardeningScript script,
        IReadOnlyList<HardeningModule> modules,
        bool createRestorePoint,
        bool dryRun = false)
    {
        var body = new StringBuilder();

        if (createRestorePoint && !dryRun)
        {
            // Checkpoint-Computer reports the 24-hour throttle as a warning, not as
            // an error, so its success alone proves nothing. CreateCheckpointBody
            // reports a point as created only after it finds a new one.
            const string description = RestorePoint.BeforeHardeningDescription;
            var escaped = ElevatedPowerShellSession.EscapeSingleQuoted(description);
            body.AppendLine($"$description = '{escaped}'");
            body.AppendLine($"$marker = '{escaped}'");
            body.AppendLine(RestorePoints.RestorePointPowerShell.CreateCheckpointBody);
        }

        // A preview checks without changing anything, so it runs -Audit instead
        // of -Harden. -Force answers Yes to the Ask-YesNo prompts, because the
        // user already confirmed the apply in the GUI.
        // The script ends with "exit", which ends the host process. Each module
        // therefore runs in its own powershell.exe child, so one exit cannot end
        // the rest of the batch. The child path comes from $PSHOME, not from
        // PATH, because the elevated process inherits PATH from the user's
        // environment. The child inherits the module path that the guard reset,
        // and the script resets it again before its first cmdlet. Every child
        // runs the staged copy of the bytes that the guard verified, never a
        // path the user can write.
        var mode = dryRun ? "-Audit" : "-Harden";
        var force = dryRun ? "" : " -Force";
        foreach (var module in modules)
        {
            var alias = ElevatedPowerShellSession.EscapeSingleQuoted(module.Id);
            body.AppendLine($"& \"$PSHOME\\powershell.exe\" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File {HardeningScript.PathVariable} {mode} -Module '{alias}' -Json{force}");
        }

        // WrapRun stages the script first, so a failed staging aborts the run
        // before the restore point is created.
        return "$ErrorActionPreference = 'Continue'\r\n" + script.WrapRun(body.ToString());
    }
}
