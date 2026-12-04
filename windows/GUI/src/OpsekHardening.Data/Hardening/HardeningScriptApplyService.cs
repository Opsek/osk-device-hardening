using System.Runtime.CompilerServices;
using System.Text;
using OpsekHardening.Data.Audit;
using OpsekHardening.Data.PowerShell;
using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Data.Hardening;

/// <summary>
/// Applies the selected modules in ONE elevated session: the wrapper
/// script optionally creates a System Restore point, then invokes
/// hardening-windows.ps1 -Harden -Module &lt;alias&gt; once per selection.
/// One UAC prompt for the whole batch.
///
/// Per invocation start/summary lines are collapsed: the service emits
/// its own Started up front and one Finished with the aggregate at the
/// end.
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

        // The elevated child has exited by now (ReadLinesAsync drains then waits).
        // A silent failure leaves the GUI reporting a successful apply. Mirror the
        // audit service's zero-row guard and surface a non-zero exit code so a
        // blocked wrapper, wrong script path, or tamper-abort is never "success".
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
            // Verified restore point: the 24h throttle surfaces as a WARNING, not
            // an error, so Checkpoint-Computer alone can't be trusted. Creation is
            // only reported after re-checking for a new point.
            const string description = RestorePoint.BeforeHardeningDescription;
            var escaped = ElevatedPowerShellSession.EscapeSingleQuoted(description);
            body.AppendLine($"$description = '{escaped}'");
            body.AppendLine($"$marker = '{escaped}'");
            body.AppendLine(RestorePoints.RestorePointPowerShell.CreateCheckpointBody);
        }

        // A preview checks without changing anything: -Audit instead of -Harden.
        // -Force auto-answers Ask-YesNo prompts; the GUI already confirmed Apply.
        // The script ends in "exit", which terminates the host process, so each
        // module runs in its own powershell.exe child: one exit cannot cut the rest
        // of the batch short. The child is resolved from $PSHOME, not from PATH,
        // which the elevated process inherits from the user's environment. It
        // inherits the module path the guard reset, and the script resets it
        // again before its first cmdlet. Every child runs the staged copy of
        // the bytes the guard verified, never a user writable path.
        var mode = dryRun ? "-Audit" : "-Harden";
        var force = dryRun ? "" : " -Force";
        foreach (var module in modules)
        {
            var alias = ElevatedPowerShellSession.EscapeSingleQuoted(module.Id);
            body.AppendLine($"& \"$PSHOME\\powershell.exe\" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File {HardeningScript.PathVariable} {mode} -Module '{alias}' -Json{force}");
        }

        // Staging runs first, so a failed check aborts before the restore point.
        return "$ErrorActionPreference = 'Continue'\r\n" + script.WrapRun(body.ToString());
    }
}
