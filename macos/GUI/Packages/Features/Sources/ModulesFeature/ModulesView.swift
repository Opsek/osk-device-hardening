import SwiftUI
import Domain
import DesignSystem
import Localization
import SharedFeatureUI

/// Modules screen, handoff layout: preset selector card up top (with the
/// live selection counter and Apply/Clear), an ink progress banner while an
/// apply runs, then one card per category with the module checklists.
/// Confirmation and completion render as in-window modals over a blurred
/// page rather than title-bar sheets.
public struct ModulesView: View {
    @StateObject private var viewModel: ModulesViewModel

    public init(viewModel: ModulesViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ProfileSelectorCard(
                    activePreset: activePreset,
                    customCount: viewModel.selectionCount,
                    selectionCount: viewModel.selectionCount,
                    applyTitle: viewModel.applyButtonTitle,
                    canApply: viewModel.hasSelection && !viewModel.isApplying,
                    onPickRecommended: { viewModel.selectRecommendedPreset() },
                    onPickStrict: { viewModel.selectParanoidPreset() },
                    onApply: { Task { await viewModel.requestApply() } },
                    onClear: { viewModel.resetSelection() }
                )
                .disabled(viewModel.isApplying)

                if viewModel.isApplying {
                    ApplyProgressBanner(
                        title: viewModel.runTitle,
                        label: viewModel.applyProgressLabel,
                        progress: viewModel.applyProgress
                    )
                }

                if !viewModel.isApplying, let err = viewModel.applyError {
                    applyErrorBanner(err)
                }

                if !viewModel.isApplying,
                   let appliedAt = viewModel.appliedAt,
                   viewModel.lastApplyCount > 0 {
                    appliedBanner(count: viewModel.lastApplyCount, at: appliedAt)
                }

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
            }
            .padding(OpsekSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opsekOverlayScrollers()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OpsekColors.background)
        .announcesError(viewModel.applyError)
        .opsekModal(isPresented: strictGateBinding) {
            StrictGateSheet(
                moduleCount: viewModel.strictModuleCount,
                onCancel: viewModel.cancelStrictGate,
                onConfirm: viewModel.confirmStrictGate
            )
        }
        .opsekModal(item: pendingApplyBinding) { pending in
            ApplyConfirmationSheet(
                context: .init(
                    applyTitle: pending.applyTitle,
                    appliesSummary: pending.appliesSummary,
                    plannedSnapshotPath: pending.plannedSnapshotPath,
                    startAtStepTwo: pending.startAtStepTwo,
                    initialBehavior: pending.initialBehavior
                ),
                onConfirm: { behavior, dontAskAgain, dryRun in
                    Task {
                        await viewModel.confirmPendingApply(
                            behavior: behavior,
                            dontAskAgain: dontAskAgain,
                            dryRun: dryRun
                        )
                    }
                },
                onCancel: viewModel.cancelPendingApply
            )
        }
        .opsekModal(item: $viewModel.completionResult) { result in
            OperationResultSheet(
                result: result,
                onDismiss: { viewModel.dismissCompletion() },
                primaryActionTitle: viewModel.holdApply != nil
                    ? String(localized: L.Modules.applyNow)
                    : nil,
                onPrimaryAction: viewModel.holdApply != nil
                    ? { Task { await viewModel.applyNow() } }
                    : nil
            )
        }
    }

    private var strictGateBinding: Binding<Bool> {
        Binding(
            get: { viewModel.strictGateRequested },
            set: { newValue in
                if !newValue { viewModel.cancelStrictGate() }
            }
        )
    }

    // MARK: - Derived state

    /// Module groups in their fixed display order.
    private var sortedGroups: [ModuleGroup] {
        ModuleGroup.allCases.sorted(by: { $0.ordinal < $1.ordinal })
    }

    /// Which preset row lights up: exact match against the preset unions,
    /// anything else reads as Custom.
    private var activePreset: ProfileSelectorCard.Preset {
        let selection = viewModel.selectedIDs.union(viewModel.appliedIDs)
        if selection == ModuleCatalog.recommendedSelection.union(viewModel.appliedIDs) {
            return .recommended
        }
        if selection == ModuleCatalog.paranoidSelection.union(viewModel.appliedIDs) {
            return .strict
        }
        return .custom
    }

    // MARK: - Banners

    /// Compact, calm banner for an apply that did not complete (most often
    /// the user cancelled the password prompt).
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
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.banner, style: .continuous)
                .fill(OpsekColors.danger.opacity(0.08))
        )
    }

    /// Post-apply confirmation strip: what ran, when, and where the
    /// restore point safety net lives.
    private func appliedBanner(count: Int, at date: Date) -> some View {
        HStack(spacing: 9) {
            Image(systemName: "checkmark.circle")
                .opsekFont(.iconMedium)
                .foregroundStyle(OpsekColors.success)
                .accessibilityHidden(true)
            Text(appliedBannerText(count: count, at: date))
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.t65)
            Spacer(minLength: 0)
            Text(restorePointLabel)
                .opsekFont(.monoSmall)
                .foregroundStyle(OpsekColors.t45)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 380, alignment: .trailing)
                .help(String(localized: L.Modules.Banner.restoreHelp))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.banner, style: .continuous)
                .fill(OpsekColors.success.opacity(0.09))
        )
    }

    private func appliedBannerText(count: Int, at date: Date) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        if count == 1 {
            return String(localized: L.Modules.Banner.appliedOne(time: time))
        }
        return String(localized: L.Modules.Banner.appliedOther(count: count, time: time))
    }

    private var restorePointLabel: String {
        if let path = viewModel.lastSnapshotPath {
            return String(localized: L.Modules.Banner.restorePoint(path))
        }
        return String(localized: L.Modules.Banner.noRestorePoint)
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

/// Ink banner with a spinner, step label and a thin accent progress line
/// hugging the bottom edge, straight from the handoff.
struct ApplyProgressBanner: View {
    let title: String
    let label: String?
    let progress: Double?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 13) {
                RingSpinner()
                Text(title)
                    .opsekFont(.titleSmall)
                    .foregroundStyle(OpsekColors.textOnChrome)
                Spacer()
                if let label {
                    Text(label)
                        .opsekFont(.mono)
                        .foregroundStyle(OpsekColors.textOnChrome.opacity(0.5))
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 18)

            GeometryReader { proxy in
                Rectangle()
                    .fill(OpsekColors.accent)
                    .frame(width: proxy.size.width * (progress ?? 0))
                    .animation(.linear(duration: 0.2), value: progress)
            }
            .frame(height: 2)
        }
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                .fill(OpsekColors.inkCard)
        )
        .clipShape(RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(title). \(label ?? "")"))
    }
}

/// 15pt ring spinner from the handoff: a white-20% ring with an accent
/// quarter arc sweeping around (0.8s per turn).
private struct RingSpinner: View {
    @Environment(\.opsekUIScale) private var uiScale
    @State private var spinning = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(OpsekColors.textOnChrome.opacity(0.2), lineWidth: 2)
            Circle()
                .trim(from: 0, to: 0.25)
                .stroke(
                    OpsekColors.accent,
                    style: StrokeStyle(lineWidth: 2, lineCap: .round)
                )
                .rotationEffect(.degrees(spinning ? 360 : 0))
                .animation(
                    .linear(duration: 0.8).repeatForever(autoreverses: false),
                    value: spinning
                )
        }
        .frame(width: 15 * uiScale, height: 15 * uiScale)
        .onAppear { spinning = true }
        .accessibilityHidden(true)
    }
}

private struct IdentifiedModulesPending: Identifiable, Equatable {
    let underlying: ModulesViewModel.PendingApply
    var id: String { underlying.plannedSnapshotPath.path }
    var plannedSnapshotPath: URL { underlying.plannedSnapshotPath }
    var count: Int { underlying.count }
    var applyTitle: String { underlying.applyTitle }
    var appliesSummary: String { underlying.appliesSummary }
    var startAtStepTwo: Bool { underlying.startAtStepTwo }
    var initialBehavior: BackupBehavior { underlying.initialBehavior }
    init(_ p: ModulesViewModel.PendingApply) { underlying = p }
}
