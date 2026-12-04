using System.Runtime.CompilerServices;
using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.Entities;
using OpsekHardening.Domain.UseCases;
using OpsekHardening.Features.Dashboard;
using OpsekHardening.Localization;
using Xunit;

namespace OpsekHardening.Features.Tests;

public class DashboardViewModelTests
{
    [Fact]
    public void FixButton_NamesTheTotal_WhenSomeFindingsNeedManualSteps()
    {
        // Disk encryption is check only: it counts in the chip, not in the button.
        var viewModel = WithResults(("UAC", CheckStatus.Fail), ("ScreenTimeout", CheckStatus.Fail), ("DiskEncryption", CheckStatus.Fail));

        Assert.Equal(3, viewModel.ToFixCount);
        Assert.Equal(2, viewModel.FixableCount);
        Assert.Equal(string.Format(Loc.T("dashboard.fixSomeFindings"), 2, 3), viewModel.FixButtonText);
        Assert.True(viewModel.IsFixEnabled);
    }

    [Fact]
    public void FixButton_NamesTheTotal_WhenAWarningNeedsManualSteps()
    {
        var viewModel = WithResults(("UAC", CheckStatus.Fail), ("ScreenTimeout", CheckStatus.Warn));

        Assert.Equal(string.Format(Loc.T("dashboard.fixSomeFindings"), 1, 2), viewModel.FixButtonText);
    }

    [Fact]
    public void FixButton_KeepsTheShortLabel_WhenEveryFindingIsFixable()
    {
        var two = WithResults(("UAC", CheckStatus.Fail), ("ScreenTimeout", CheckStatus.Fail));
        var one = WithResults(("UAC", CheckStatus.Fail), ("ScreenTimeout", CheckStatus.Ok));

        Assert.Equal(string.Format(Loc.T("dashboard.fixNFindings"), 2), two.FixButtonText);
        Assert.Equal(Loc.T("dashboard.fixOneFinding"), one.FixButtonText);
    }

    [Fact]
    public void FixButton_IsDisabled_WhenOnlyManualFindingsRemain()
    {
        var viewModel = WithResults(("UAC", CheckStatus.Ok), ("DiskEncryption", CheckStatus.Fail));

        Assert.Equal(1, viewModel.ToFixCount);
        Assert.Equal(Loc.T("dashboard.fixFindings"), viewModel.FixButtonText);
        Assert.False(viewModel.IsFixEnabled);
    }

    [Fact]
    public void FixSomeFindings_ReadsInEnglish()
    {
        Assert.Equal("Fix 7 of 8 findings", string.Format(StringTables.English["dashboard.fixSomeFindings"], 7, 8));
    }

    private static DashboardViewModel WithResults(params (string Id, CheckStatus Status)[] results)
    {
        var viewModel = new DashboardViewModel(
            new RunSecurityAuditUseCase(new NoOpAuditService()),
            new ApplyModulesUseCase(new NoOpApplyService()),
            new FakeSettingsStore(),
            new DeviceInfo("Windows 11 Pro", "Professional", "26100", "TEST-PC", "ARM64"));
        var checks = results
            .Select(r =>
            {
                var module = ModuleCatalog.All.Single(m => m.Id == r.Id);
                return new SecurityCheckResult(module.ScriptName, r.Status, "", module.Group);
            })
            .ToList();
        viewModel.Summary = new SecurityAuditSummary(checks, DateTimeOffset.Now, null);
        return viewModel;
    }

    private sealed class NoOpAuditService : ISecurityAuditService
    {
        public async IAsyncEnumerable<AuditEvent> RunAuditAsync(
            [EnumeratorCancellation] CancellationToken cancellationToken = default)
        {
            await Task.CompletedTask;
            yield break;
        }
    }

    private sealed class NoOpApplyService : IHardeningApplyService
    {
        public async IAsyncEnumerable<AuditEvent> ApplyAsync(
            IReadOnlyList<HardeningModule> modules,
            bool createRestorePoint,
            bool dryRun = false,
            [EnumeratorCancellation] CancellationToken cancellationToken = default)
        {
            await Task.CompletedTask;
            yield break;
        }
    }

    private sealed class FakeSettingsStore : ISettingsStore
    {
        public AppSettings Load() => AppSettings.Defaults;

        public void Save(AppSettings settings)
        {
        }

        public void Update(Action<MutableAppSettings> change)
        {
        }
    }
}
