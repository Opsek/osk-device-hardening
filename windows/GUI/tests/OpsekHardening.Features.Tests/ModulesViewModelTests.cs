using System.Runtime.CompilerServices;
using OpsekHardening.Domain.Abstractions;
using OpsekHardening.Domain.Entities;
using OpsekHardening.Domain.UseCases;
using OpsekHardening.Features.Modules;
using OpsekHardening.Localization;
using Xunit;

namespace OpsekHardening.Features.Tests;

public class ModulesViewModelTests
{
    [Fact]
    public void PreselectFailing_ClearsEveryAppliedMark()
    {
        var viewModel = CreateViewModel();
        var failing = viewModel.AllItems.First(i => !i.Module.IsCheckOnly);
        var holding = viewModel.AllItems.First(i => !i.Module.IsCheckOnly && i.Module.Id != failing.Module.Id);
        MarkApplied(failing);
        MarkApplied(holding);

        viewModel.PreselectFailing(new[] { failing.Module.Id });

        // The new scan supersedes the session marks: a module that fails
        // again can be applied again, and a passing one is an ordinary row.
        Assert.False(failing.IsApplied);
        Assert.False(holding.IsApplied);
        Assert.True(failing.IsSelected);
        Assert.False(holding.IsSelected);
    }

    [Fact]
    public void PreselectFailing_LeavesNoRowLockedButUnchecked()
    {
        var viewModel = CreateViewModel();
        var remediable = viewModel.AllItems.Where(i => !i.Module.IsCheckOnly).ToList();
        foreach (var item in remediable.Take(4))
        {
            MarkApplied(item);
        }

        viewModel.PreselectFailing(new[] { remediable[0].Module.Id, remediable[5].Module.Id });

        // An applied row is drawn locked and checked. An applied but unchecked
        // row has no visual state of its own and reads as "not available".
        Assert.All(viewModel.AllItems, i => Assert.True(!i.IsApplied || i.IsSelected, i.Module.Id));
        Assert.Equal(2, viewModel.SelectionCount);
    }

    [Fact]
    public void PreselectFailing_SelectsExactlyTheFailingRemediableModules()
    {
        var viewModel = CreateViewModel();
        var wanted = viewModel.AllItems
            .Where(i => !i.Module.IsCheckOnly)
            .Take(3)
            .Select(i => i.Module.Id)
            .ToList();

        viewModel.PreselectFailing(wanted);

        var selectedIds = viewModel.AllItems
            .Where(i => i.IsSelected)
            .Select(i => i.Module.Id)
            .ToHashSet(StringComparer.OrdinalIgnoreCase);
        Assert.Equal(wanted.ToHashSet(StringComparer.OrdinalIgnoreCase), selectedIds);
    }

    [Fact]
    public void PreselectFailing_NeverSelectsCheckOnlyModules()
    {
        var viewModel = CreateViewModel();
        var checkOnly = viewModel.AllItems.First(i => i.Module.IsCheckOnly);

        viewModel.PreselectFailing(new[] { checkOnly.Module.Id });

        Assert.False(checkOnly.IsSelected);
    }

    [Fact]
    public void BeginApply_UsesTheSingular_ForOneCustomModule()
    {
        var viewModel = CreateViewModel();
        var remediable = viewModel.AllItems.Where(i => !i.Module.IsCheckOnly && !i.Module.EnterpriseOnly).ToList();

        viewModel.PreselectFailing(new[] { remediable[0].Module.Id });
        viewModel.BeginApply();

        Assert.Equal(Loc.T("modules.confirmCustomOne"), viewModel.PendingTitle);
        Assert.Equal(Loc.T("modules.appliesSummaryOne"), viewModel.PendingAppliesSummary);
    }

    [Fact]
    public void BeginApply_KeepsThePlural_ForTwoCustomModules()
    {
        var viewModel = CreateViewModel();
        var remediable = viewModel.AllItems.Where(i => !i.Module.IsCheckOnly && !i.Module.EnterpriseOnly).ToList();

        viewModel.PreselectFailing(new[] { remediable[0].Module.Id, remediable[1].Module.Id });
        viewModel.BeginApply();

        Assert.Equal(string.Format(Loc.T("modules.confirmCustom"), 2), viewModel.PendingTitle);
        Assert.Equal(string.Format(Loc.T("modules.appliesSummary"), 2), viewModel.PendingAppliesSummary);
    }

    private static ModulesViewModel CreateViewModel() =>
        new(new ApplyModulesUseCase(new NoOpApplyService()), new FakeSettingsStore());

    /// <summary>What a completed apply leaves on a row (MarkApplied).</summary>
    private static void MarkApplied(ModuleItemViewModel item)
    {
        item.IsApplied = true;
        item.IsSelected = true;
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
