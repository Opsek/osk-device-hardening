namespace OpsekHardening.Domain.Entities;

/// <summary>
/// Streamed progress events for a live audit or apply run, decoded from
/// the script's -Json output.
/// </summary>
public abstract record AuditEvent
{
    /// <summary>The elevated script started. ModuleCount sets the progress total.</summary>
    public sealed record Started(int ModuleCount, string? OsName, string? Edition) : AuditEvent;

    /// <summary>One check finished.</summary>
    public sealed record Row(SecurityCheckResult Result) : AuditEvent;

    /// <summary>Harden mode ran Apply on a failing module. Changed is false when Apply changed nothing or skipped the module.</summary>
    public sealed record Applied(string ModuleName, bool Changed = true) : AuditEvent;

    /// <summary>One module threw. The run continues with the next module.</summary>
    public sealed record ModuleError(string ModuleName, string Message) : AuditEvent;

    /// <summary>Restore point creation outcome, emitted before an apply run.</summary>
    public sealed record RestorePointResult(bool Created, string? Detail) : AuditEvent;

    /// <summary>The run completed. Summary holds the final results.</summary>
    public sealed record Finished(SecurityAuditSummary Summary) : AuditEvent;
}
