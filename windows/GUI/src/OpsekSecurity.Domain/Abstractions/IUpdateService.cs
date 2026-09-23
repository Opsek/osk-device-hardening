using OpsekSecurity.Domain.Entities;

namespace OpsekSecurity.Domain.Abstractions;

public interface IUpdateService
{
    Task<UpdateCheckResult> CheckAsync(CancellationToken cancellationToken = default);
}
