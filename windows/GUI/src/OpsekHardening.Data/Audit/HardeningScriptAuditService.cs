using System.Runtime.CompilerServices;
using OpsekHardening.Data.PowerShell;
using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Data.Audit;

/// <summary>
/// Streams a read only audit: one elevated PowerShell session running
/// hardening-windows.ps1 -Audit -Json, decoded line by line.
///
/// The final summary is always rebuilt from the accumulated rows rather
/// than trusted from the script's own summary line, so a truncated run
/// still yields a coherent (partial) result.
/// </summary>
public sealed class HardeningScriptAuditService : ISecurityAuditService
{
    private readonly Func<HardeningScript> _scriptProvider;

    public HardeningScriptAuditService(Func<HardeningScript>? scriptProvider = null)
    {
        _scriptProvider = scriptProvider ?? ScriptLocator.ReadHardeningScript;
    }

    public async IAsyncEnumerable<AuditEvent> RunAuditAsync(
        [EnumeratorCancellation] CancellationToken cancellationToken = default)
    {
        var body = BuildBody(_scriptProvider());

        var rows = new List<SecurityCheckResult>();
        string? logPath = null;

        await using var session = ElevatedPowerShellSession.Start(body);
        await foreach (var line in session.ReadLinesAsync(cancellationToken))
        {
            switch (AuditJsonParser.ParseLine(line))
            {
                case ParsedLine.Start start:
                    yield return new AuditEvent.Started(start.ModuleCount, start.Os, start.Edition);
                    break;
                case ParsedLine.Result result:
                    rows.Add(result.CheckResult);
                    yield return new AuditEvent.Row(result.CheckResult);
                    break;
                case ParsedLine.Error error:
                    yield return new AuditEvent.ModuleError(error.Module, error.Message);
                    break;
                case ParsedLine.Summary summary:
                    logPath = summary.LogPath;
                    break;
            }
        }

        if (rows.Count == 0)
        {
            throw new InvalidOperationException(
                "The audit produced no results. Check that PowerShell is available " +
                "and that the hardening script was not blocked.");
        }

        yield return new AuditEvent.Finished(
            new SecurityAuditSummary(rows, DateTimeOffset.Now, logPath));
    }

    /// <summary>Runs the verified, staged copy of the script; see <see cref="HardeningScript"/>.</summary>
    internal static string BuildBody(HardeningScript script) =>
        script.WrapRun($"& {HardeningScript.PathVariable} -Audit -Json");
}
