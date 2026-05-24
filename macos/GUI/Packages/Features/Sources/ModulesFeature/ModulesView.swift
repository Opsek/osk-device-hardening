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
            VStack(alignment: .leading, spacing: OpsekSpacing.xl) {
                header
                presetsBar
                ForEach(ModuleGroup.allCases.sorted(by: { $0.ordinal < $1.ordinal }), id: \.self) { group in
                    ModuleGroupSection(
                        group: group,
                        modules: ModuleCatalog.modules(for: group),
                        isSelected: viewModel.isSelected,
                        onToggle: viewModel.toggle,
                        selectedCount: viewModel.selectionCount(in: group)
                    )
                }
                if viewModel.isApplying || !viewModel.applyLog.isEmpty {
                    applyLogSection
                }
            }
            .padding(OpsekSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OpsekColors.background)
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
    }

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text("Modules")
                    .font(OpsekTypography.titleLarge)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text("Pick exactly which hardening functions to apply. \(viewModel.selectionCount) selected.")
                    .font(OpsekTypography.bodyMedium)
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
                    .font(OpsekTypography.labelMedium)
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

    private var applyLogSection: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            HStack {
                Text("Live output")
                    .font(OpsekTypography.titleSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
                if viewModel.isApplying {
                    ProgressView().controlSize(.small).padding(.leading, OpsekSpacing.xs)
                }
                Spacer()
            }
            LiveLogView(
                lines: viewModel.applyLog.isEmpty
                    ? [LogLine(id: 0, text: "Waiting for output…", kind: .plain)]
                    : viewModel.applyLog,
                isStreaming: viewModel.isApplying,
                maxHeight: 280
            )
            if let error = viewModel.applyError {
                Text(error)
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.danger)
            }
        }
        .padding(OpsekSpacing.xl)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surface)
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
