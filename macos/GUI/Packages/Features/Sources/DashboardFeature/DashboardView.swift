import SwiftUI
import Domain
import DesignSystem
import SharedFeatureUI

public struct DashboardView: View {
    @StateObject private var viewModel: DashboardViewModel
    @State private var showingParanoidSheet = false

    public init(viewModel: DashboardViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OpsekSpacing.xl) {
                header
                scoreSection
                tilesSection
                actionsSection
                if viewModel.isApplying || !viewModel.applyLog.isEmpty {
                    applyOutputSection
                }
            }
            .padding(OpsekSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OpsekColors.background)
        // No auto-task here. Nothing privileged ever runs without an
        // explicit user click — the audit, the apply, and the snapshot
        // restore must all be initiated from a button. Auto-launching
        // any of these would break the calm-clinical promise that the
        // app never surprises the user.
        .sheet(isPresented: $showingParanoidSheet) {
            ParanoidConfirmationSheet(
                onCancel: { showingParanoidSheet = false },
                onConfirm: {
                    showingParanoidSheet = false
                    Task { await viewModel.requestApply(profile: .paranoid) }
                }
            )
        }
        .sheet(item: pendingApplyBinding) { pending in
            ApplyConfirmationSheet(
                context: .init(
                    title: "Apply \(pending.profile.displayName)",
                    plannedSnapshotPath: pending.plannedSnapshotPath
                ),
                onChoice: { behavior, dontAskAgain in
                    Task { await viewModel.confirmPendingApply(behavior: behavior, dontAskAgain: dontAskAgain) }
                },
                onCancel: {
                    viewModel.cancelPendingApply()
                }
            )
        }
    }

    /// Identifiable adapter so SwiftUI .sheet(item:) can drive presentation
    /// from the ViewModel's `pendingApply` without an extra @State mirror.
    private var pendingApplyBinding: Binding<IdentifiedPending?> {
        Binding(
            get: { viewModel.pendingApply.map(IdentifiedPending.init) },
            set: { newValue in
                if newValue == nil {
                    viewModel.cancelPendingApply()
                }
            }
        )
    }

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text("Security Dashboard")
                    .font(OpsekTypography.titleLarge)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text("Audit your Mac and apply hardening from one place.")
                    .font(OpsekTypography.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
            }
            Spacer()
            PrimaryButton(
                viewModel.auditOutput == nil ? "Run security check" : "Re-run check",
                systemImage: viewModel.auditOutput == nil ? "shield.lefthalf.filled" : "arrow.clockwise"
            ) {
                Task { await viewModel.refreshAudit() }
            }
            .disabled(viewModel.isAuditing)
        }
    }

    private var scoreSection: some View {
        HStack(spacing: OpsekSpacing.xxl) {
            SecurityScoreGauge(score: viewModel.score, band: viewModel.scoreBand)
            VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
                Text(scoreHeadline)
                    .font(OpsekTypography.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text(scoreSubhead)
                    .font(OpsekTypography.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
                if let error = viewModel.auditError {
                    Text(error)
                        .font(OpsekTypography.caption)
                        .foregroundStyle(OpsekColors.danger)
                }
            }
            Spacer()
        }
        .padding(OpsekSpacing.xl)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surface)
        )
    }

    private var tilesSection: some View {
        AuditStatusTiles(summary: viewModel.summary)
    }

    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            Text("Hardening actions")
                .font(OpsekTypography.titleSmall)
                .foregroundStyle(OpsekColors.textPrimary)

            HStack(spacing: OpsekSpacing.md) {
                PrimaryButton(viewModel.recommendedButtonTitle, systemImage: "checkmark.shield") {
                    Task { await viewModel.requestApply(profile: .recommended) }
                }
                .disabled(viewModel.isApplying)

                Toggle("Lockdown Mode", isOn: $viewModel.lockdownEnabled)
                    .toggleStyle(.switch)
                    .tint(OpsekColors.accent)
                    .foregroundStyle(OpsekColors.textPrimary)
            }

            DangerButton(
                viewModel.paranoidButtonTitle,
                subtitle: "Maximum hardening — may break workflows",
                systemImage: "exclamationmark.shield.fill"
            ) {
                showingParanoidSheet = true
            }
            .disabled(viewModel.isApplying)
        }
        .padding(OpsekSpacing.xl)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surface)
        )
    }

    private var applyOutputSection: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            HStack {
                Text("Live output")
                    .font(OpsekTypography.titleSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
                if viewModel.isApplying {
                    ProgressView()
                        .controlSize(.small)
                        .padding(.leading, OpsekSpacing.xs)
                }
                Spacer()
            }
            LiveLogView(
                lines: viewModel.applyLog.isEmpty
                    ? [LogLine(id: 0, text: "Waiting for output…", kind: .plain)]
                    : viewModel.applyLog,
                isStreaming: viewModel.isApplying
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

    // MARK: - Score copy

    private var scoreHeadline: String {
        switch viewModel.scoreBand {
        case .strong: return "Strong posture"
        case .fair:   return "Room for improvement"
        case .weak:   return "Action needed"
        case .unknown: return "No audit yet"
        }
    }

    private var scoreSubhead: String {
        switch viewModel.scoreBand {
        case .strong: return "Most controls are in place. Keep an eye on remaining warnings."
        case .fair:   return "Several controls are missing. Apply Recommended to fix the easy ones."
        case .weak:   return "Critical controls are off. Run the recommended profile or consider Paranoid Mode."
        case .unknown: return "Click Run security check above to see how your Mac is configured. The check is read-only — nothing on your system will change."
        }
    }
}

/// Wraps a PendingApply value so it can drive `.sheet(item:)`. Identity is
/// derived from the planned snapshot path which is unique per request.
private struct IdentifiedPending: Identifiable, Equatable {
    let underlying: DashboardViewModel.PendingApply
    var id: String { underlying.plannedSnapshotPath.path }
    var profile: ScriptProfile { underlying.profile }
    var plannedSnapshotPath: URL { underlying.plannedSnapshotPath }

    init(_ pending: DashboardViewModel.PendingApply) {
        self.underlying = pending
    }
}

private extension ScriptProfile {
    var displayName: String {
        switch self {
        case .recommended: return "Recommended"
        case .paranoid: return "Paranoid Mode"
        }
    }
}
