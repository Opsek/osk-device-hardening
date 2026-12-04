using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.Entities;

namespace OpsekHardening.Domain.UseCases;

public sealed class ManageRestorePointsUseCase(IRestorePointService restorePoints)
{
    public Task<IReadOnlyList<RestorePoint>> ListAsync(CancellationToken ct = default) =>
        restorePoints.ListAsync(ct);

    public Task<RestorePointInventory> ListWithProtectionAsync(CancellationToken ct = default) =>
        restorePoints.ListWithProtectionAsync(ct);

    public Task<string?> CreateAsync(CancellationToken ct = default) =>
        restorePoints.CreateAsync(RestorePoint.ManualDescription, ct);

    public Task OpenRestoreWizardAsync() => restorePoints.OpenSystemRestoreUiAsync();

    public Task<bool> IsProtectionEnabledAsync(CancellationToken ct = default) =>
        restorePoints.IsProtectionEnabledAsync(ct);

    public Task<string?> EnableProtectionAsync(CancellationToken ct = default) =>
        restorePoints.EnableProtectionAsync(ct);

    public Task<string?> RestoreAsync(int sequenceNumber, CancellationToken ct = default) =>
        restorePoints.RestoreAsync(sequenceNumber, ct);
}
