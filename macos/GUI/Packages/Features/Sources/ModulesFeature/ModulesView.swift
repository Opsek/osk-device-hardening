import SwiftUI
import Domain
import DesignSystem
import SharedFeatureUI

public struct ModulesView: View {
    @StateObject private var viewModel: ModulesViewModel

    public init(viewModel: ModulesViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    public var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: OpsekSpacing.xl) {
                header
                presetsBar
                    .disabled(viewModel.isApplying)
                scoreHint
                ForEach(sortedGroups, id: \.self) { group in
                    ModuleGroupSection(
                        group: group,
                        modules: ModuleCatalog.modules(for: group),
                        isSelected: viewModel.isSelected,
                        isApplied: { viewModel.appliedIDs.contains($0) },
                        onToggle: viewModel.toggle,
                        selectedCount: viewModel.selectionCount(in: group)
                    )
                }
                // Don't let the selection change mid-run; the apply already
                // captured its module list.
                .disabled(viewModel.isApplying)
                if viewModel.isApplying {
                    applyProgressSection
                }
                if !viewModel.isApplying, let err = viewModel.applyError {
                    applyErrorBanner(err)
                }
                if !viewModel.isApplying, let path = viewModel.lastSnapshotPath {
                    snapshotReassurance(path: path)
                }
                if !viewModel.isApplying, let appliedAt = viewModel.appliedAt, !viewModel.appliedIDs.isEmpty {
                    appliedSummary(count: viewModel.appliedIDs.count, at: appliedAt)
                }
            }
            .padding(OpsekSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OpsekColors.background)
        .announcesError(viewModel.applyError)
        .sheet(item: pendingApplyBinding) { pending in
            ApplyConfirmationSheet(
                context: .init(
                    title: "Apply \(pending.count) selected module\(pending.count == 1 ? "" : "s")",
                    plannedSnapshotPath: pending.plannedSnapshotPath
                ),
                onChoice: { behavior, dontAskAgain in
                    Task { await viewModel.confirmPendingApply(behavior: behavior, dontAskAgain: dontAskAgain) }
                },
                onCancel: viewModel.cancelPendingApply
            )
        }
        .sheet(item: $viewModel.completionResult) { result in
            OperationResultSheet(result: result) {
                viewModel.dismissCompletion()
            }
        }
    }

    // MARK: - Derived state

    /// Module groups in their fixed display order. Computed once per render
    /// instead of sorting inline inside the ForEach on every body evaluation.
    private var sortedGroups: [ModuleGroup] {
        ModuleGroup.allCases.sorted(by: { $0.ordinal < $1.ordinal })
    }

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text("Modules")
                    .opsekFont(.titleLarge)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text("Pick exactly which hardening functions to apply. \(viewModel.selectionCount) selected.")
                    .opsekFont(.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
            }
            Spacer()
            PrimaryButton(viewModel.applyButtonTitle, systemImage: "play.fill") {
                Task { await viewModel.requestApply() }
            }
            .disabled(!viewModel.hasSelection || viewModel.isApplying)
        }
    }

    private var presetsBar: some View {
        HStack(spacing: OpsekSpacing.md) {
            presetButton(title: "Recommended", systemImage: "checkmark.shield") {
                viewModel.selectRecommendedPreset()
            }
            presetButton(title: "Paranoid", systemImage: "exclamationmark.shield") {
                viewModel.selectParanoidPreset()
            }
            presetButton(title: "Clear selection", systemImage: "xmark.circle") {
                viewModel.resetSelection()
            }
        }
    }

    private func presetButton(title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: OpsekSpacing.sm) {
                Image(systemName: systemImage)
                Text(title)
                    .opsekFont(.labelMedium)
            }
            .foregroundStyle(OpsekColors.textPrimary)
            .padding(.horizontal, OpsekSpacing.md)
            .padding(.vertical, OpsekSpacing.sm)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                    .fill(OpsekColors.surfaceElevated)
            )
        }
        .buttonStyle(.plain)
    }

    /// Clarifies that picking modules is a plan, not a measurement. The
    /// security score on the Dashboard reflects the real system state and only
    /// changes after you apply and then re-run the check, so selecting or
    /// deselecting here will not move the score on its own.
    private var scoreHint: some View {
        HStack(alignment: .top, spacing: OpsekSpacing.sm) {
            Image(systemName: "info.circle")
                .foregroundStyle(OpsekColors.accent)
                .padding(.top, 2)
                .accessibilityHidden(true)
            Text("Selecting modules plans what to apply. Your security score updates after you Apply, then re-run the check on the Dashboard.")
                .opsekFont(.caption)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(OpsekSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                .fill(OpsekColors.accentWash)
        )
    }

    /// Confirms a real apply took effect: how many modules ran and when. Shown
    /// only after a non-dry-run apply (see ModulesViewModel.appliedIDs).
    private func appliedSummary(count: Int, at date: Date) -> some View {
        HStack(alignment: .top, spacing: OpsekSpacing.sm) {
            Image(systemName: "checkmark.circle.fill")
                .opsekFont(.iconSmall)
                .foregroundStyle(OpsekColors.success)
                .accessibilityHidden(true)
            Text("\(count) module\(count == 1 ? "" : "s") applied at \(date.formatted(date: .omitted, time: .shortened)). Re-run the security check on the Dashboard to see your new score.")
                .opsekFont(.caption)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(OpsekSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
        )
    }

    /// Calm progress card while a custom apply runs. The raw transcript is no
    /// longer dumped here: a successful run is confirmed by the completion
    /// popup (with the full log behind its "Show technical log" disclosure).
    private var applyProgressSection: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            HStack(spacing: OpsekSpacing.sm) {
                ProgressView().controlSize(.small)
                Text("Applying selected modules. This can take up to a minute.")
                    .opsekFont(.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
                Spacer(minLength: 0)
            }
            if let progress = viewModel.applyProgress, progress > 0 {
                VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                    ProgressView(value: progress)
                        .tint(OpsekColors.accent)
                    if let label = viewModel.applyProgressLabel {
                        Text(label)
                            .opsekFont(.caption)
                            .foregroundStyle(OpsekColors.textSecondary)
                            .monospacedDigit()
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Apply progress"))
                .accessibilityValue(Text("\(Int(progress * 100)) percent"))
            } else {
                ProgressView()
                    .progressViewStyle(.linear)
                    .tint(OpsekColors.accent)
            }
        }
        .padding(OpsekSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surface)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Applying selected modules, please wait"))
    }

    /// Compact, calm banner for an apply that did not complete (most often the
    /// user cancelled the password prompt). Carries the short, honest message
    /// instead of a raw shell log.
    private func applyErrorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: OpsekSpacing.sm) {
            Image(systemName: "exclamationmark.circle")
                .foregroundStyle(OpsekColors.danger)
                .accessibilityHidden(true)
            Text(message)
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.danger)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(OpsekSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.danger.opacity(0.08))
        )
    }

    /// Small reassurance shown after a successful apply so the snapshot
    /// safety net is always visible: the user can see exactly where the
    /// pre-change snapshot landed and that they can roll back any time.
    private func snapshotReassurance(path: String) -> some View {
        HStack(alignment: .top, spacing: OpsekSpacing.sm) {
            Image(systemName: "checkmark.shield.fill")
                .opsekFont(.iconSmall)
                .foregroundStyle(OpsekColors.accent)
            Text("Snapshot taken at \(path)")
                .opsekFont(.caption)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(OpsekSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
        )
    }

    private var pendingApplyBinding: Binding<IdentifiedModulesPending?> {
        Binding(
            get: { viewModel.pendingApply.map(IdentifiedModulesPending.init) },
            set: { newValue in
                if newValue == nil { viewModel.cancelPendingApply() }
            }
        )
    }
}

private struct IdentifiedModulesPending: Identifiable, Equatable {
    let underlying: ModulesViewModel.PendingApply
    var id: String { underlying.plannedSnapshotPath.path }
    var plannedSnapshotPath: URL { underlying.plannedSnapshotPath }
    var count: Int { underlying.count }
    init(_ p: ModulesViewModel.PendingApply) { underlying = p }
}
