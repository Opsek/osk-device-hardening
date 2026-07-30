import SwiftUI
import Domain
import DesignSystem
import SharedFeatureUI

public struct DashboardView: View {
    @StateObject private var viewModel: DashboardViewModel
    @State private var showingParanoidSheet = false
    @State private var detailLevel: SecurityCheckLevel?
    @State private var advancedExpanded = false

    public init(viewModel: DashboardViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    public var body: some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: OpsekSpacing.xl) {
                    header
                    boardSection
                    // Actions sit between the board and the findings so the
                    // "what do I do about it" affordance never falls below
                    // the fold behind a long results table.
                    actionsSection
                    AuditResultsTable(
                        summary: boardSummary,
                        isAuditing: viewModel.isAuditing
                    )
                    if viewModel.auditOutput != nil {
                        manualProtectionsCard
                    }
                    if !viewModel.isApplying, let err = viewModel.applyError {
                        applyErrorBanner(err)
                    }
                }
                .padding(OpsekSpacing.xl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(OpsekColors.background)

            if viewModel.isApplying {
                applyingOverlay
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OpsekColors.background)
        .announcesError(viewModel.auditError)
        .announcesError(viewModel.applyError)
        // No auto-task. Nothing privileged runs without an explicit user
        // click: the audit, the apply, and the snapshot restore must all
        // start from a button.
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
        .sheet(item: $detailLevel) { level in
            DetailedResultsSheet(
                level: level,
                results: viewModel.summary?.results ?? [],
                onDismiss: { detailLevel = nil }
            )
        }
        .sheet(item: $viewModel.completionResult) { result in
            OperationResultSheet(result: result) {
                viewModel.dismissCompletion()
            }
        }
        // While the overlay is up, hide the dimmed content from VoiceOver so it
        // cannot tab into controls behind the blocking layer.
        .accessibilityHidden(viewModel.isApplying)
    }

    private var applyingOverlay: some View {
        ZStack {
            OpsekColors.scrim.opacity(0.55)
            VStack(spacing: OpsekSpacing.lg) {
                ProgressView()
                    .controlSize(.large)
                    .tint(OpsekColors.accent)
                VStack(spacing: OpsekSpacing.xs) {
                    Text("Applying hardening")
                        .opsekFont(.titleSmall)
                        .foregroundStyle(OpsekColors.textPrimary)
                    Text("This can take up to a minute. Please keep the app open.")
                        .opsekFont(.bodyMedium)
                        .foregroundStyle(OpsekColors.textSecondary)
                        .multilineTextAlignment(.center)
                }
                if let progress = viewModel.applyProgress, progress > 0 {
                    VStack(spacing: OpsekSpacing.xs) {
                        ProgressView(value: progress)
                            .tint(OpsekColors.accent)
                            .frame(width: 220)
                        if let label = viewModel.applyProgressLabel {
                            Text(label)
                                .opsekFont(.caption)
                                .foregroundStyle(OpsekColors.textSecondary)
                                .monospacedDigit()
                        }
                    }
                }
            }
            .padding(OpsekSpacing.xxl)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                    .fill(OpsekColors.surfaceElevated)
            )
            .shadow(radius: 30)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel(Text("Applying hardening, please wait"))
    }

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

    /// Board header: title on the left, the machine's identity chips and the
    /// re-run affordance on the right. The Run button only appears once the
    /// user has audited at least once, so the empty-state CTA in the score
    /// card is the starting point on first open.
    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text("Your Mac security at a glance")
                    .opsekFont(.titleLarge)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("See how your Mac is configured, then improve it in one click.")
                    .opsekFont(.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
            }
            Spacer()
            HStack(spacing: OpsekSpacing.md) {
                if let info = viewModel.deviceInfo {
                    DeviceChipsRow(info: info)
                }
                if viewModel.auditOutput != nil {
                    PrimaryButton(
                        "Re-run check",
                        systemImage: "arrow.clockwise"
                    ) {
                        Task { await viewModel.refreshAudit() }
                    }
                    .disabled(viewModel.isAuditing || viewModel.isApplying)
                }
            }
        }
    }

    /// The status board: score card on the left, category bento on the
    /// right. The score card owns the idle / auditing / done states; the
    /// bento mirrors them passively so the board never jumps between
    /// different layouts.
    private var boardSection: some View {
        HStack(alignment: .top, spacing: OpsekSpacing.md) {
            SecurityScoreCard(
                output: viewModel.auditOutput,
                isAuditing: viewModel.isAuditing,
                isApplying: viewModel.isApplying,
                auditError: viewModel.auditError,
                lastAuditedAt: viewModel.lastAuditedAt,
                liveResults: viewModel.liveResults,
                currentCheckMessage: viewModel.currentCheckMessage,
                expectedCheckCount: viewModel.expectedCheckCount,
                onRunAudit: {
                    Task { await viewModel.refreshAudit() }
                },
                onSelectLevel: { level in
                    detailLevel = level
                }
            )
            .frame(width: 360)
            .frame(maxHeight: .infinity)

            CategoryBentoGrid(
                summary: boardSummary,
                isAuditing: viewModel.isAuditing
            )
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// During a scan the board renders the partial live summary so cells and
    /// findings fill in as rows arrive; otherwise the last full audit.
    private var boardSummary: SecurityAuditSummary? {
        viewModel.isAuditing ? viewModel.liveSummary : viewModel.summary
    }

    /// The hardening actions stay visible at all times so users see what
    /// the app can do, but the primary buttons are disabled until the
    /// first audit completes. This enforces the look-understand-act
    /// sequence without hiding the affordances entirely.
    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            HStack(alignment: .firstTextBaseline) {
                Text("Hardening actions")
                    .opsekFont(.titleSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
                Spacer()
            }

            if !actionsUnlocked {
                actionsLockedHint
            }

            PrimaryButton(viewModel.recommendedButtonTitle, systemImage: "checkmark.shield") {
                Task { await viewModel.requestApply(profile: .recommended) }
            }
            .disabled(recommendedDisabled)

            if showAllClear(canApply: viewModel.canApplyRecommended) {
                allClearHint("All Recommended controls that can be applied automatically are already in place.")
            }

            DisclosureGroup(isExpanded: $advancedExpanded) {
                VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
                    Text("Paranoid Mode applies the most restrictive profile. It can break workflows. Use only if you understand the trade-offs.")
                        .opsekFont(.caption)
                        .foregroundStyle(OpsekColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    DangerButton(
                        viewModel.paranoidButtonTitle,
                        subtitle: "Maximum hardening. May break workflows.",
                        systemImage: "exclamationmark.shield.fill"
                    ) {
                        showingParanoidSheet = true
                    }
                    .disabled(paranoidDisabled)

                    if showAllClear(canApply: viewModel.canApplyParanoid) {
                        allClearHint("All Paranoid controls that can be applied automatically are already in place.")
                    }
                }
                .padding(.top, OpsekSpacing.sm)
            } label: {
                Text("Advanced")
                    .opsekFont(.labelMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
            }
            .tint(OpsekColors.textSecondary)

            HStack(alignment: .top, spacing: OpsekSpacing.xs) {
                Image(systemName: "clock.arrow.circlepath")
                    .opsekFont(.iconCaption)
                    .foregroundStyle(OpsekColors.textMuted)
                    .padding(.top, 2)
                    .accessibilityHidden(true)
                Text("Every Apply automatically creates a snapshot. You can restore at any time from the Snapshots tab.")
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, OpsekSpacing.xs)
        }
        .padding(OpsekSpacing.xl)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surface)
        )
    }

    private var actionsLockedHint: some View {
        HStack(alignment: .top, spacing: OpsekSpacing.sm) {
            Image(systemName: "info.circle")
                .foregroundStyle(OpsekColors.accent)
                .padding(.top, 2)
                .accessibilityHidden(true)
            Text("Run a security check first so you can see what needs fixing before you change anything.")
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(OpsekSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.accentWash)
        )
    }

    private var actionsUnlocked: Bool {
        viewModel.auditOutput != nil
    }

    /// Recommended/Paranoid are actionable only after an audit, when no audit or
    /// apply is in flight, and while the profile still has something it can
    /// auto-fix. Re-applying a fully-applied profile is pointless, so the
    /// button goes quiet instead.
    private var recommendedDisabled: Bool {
        !actionsUnlocked || viewModel.isApplying || viewModel.isAuditing || !viewModel.canApplyRecommended
    }

    private var paranoidDisabled: Bool {
        !actionsUnlocked || viewModel.isApplying || viewModel.isAuditing || !viewModel.canApplyParanoid
    }

    /// Show the "already in place" note only when the profile is genuinely done
    /// (audited, idle, nothing left to fix), not when it is merely locked or busy.
    private func showAllClear(canApply: Bool) -> Bool {
        actionsUnlocked && !viewModel.isApplying && !viewModel.isAuditing && !canApply
    }

    private func allClearHint(_ text: String) -> some View {
        HStack(alignment: .top, spacing: OpsekSpacing.xs) {
            Image(systemName: "checkmark.circle")
                .opsekFont(.iconCaption)
                .foregroundStyle(OpsekColors.success)
                .padding(.top, 2)
                .accessibilityHidden(true)
            Text(text)
                .opsekFont(.caption)
                .foregroundStyle(OpsekColors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Banner for an apply that did not complete (most often the user
    /// cancelled the password prompt). Progress shows in the full-screen
    /// overlay and success in the completion popup, so this only carries the
    /// short "no changes were made" message.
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

    /// Three protections Apple does not let any tool switch on for you. Shown
    /// plainly for a non technical user, with a direct link to Apple's own
    /// instructions for each. Uses the calm warning tint, not red, so it reads
    /// as guidance rather than an alarm.
    private var manualProtectionsCard: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.md) {
            HStack(spacing: OpsekSpacing.sm) {
                Image(systemName: "hand.raised.fill")
                    .foregroundStyle(OpsekColors.warning)
                    .accessibilityHidden(true)
                Text("Turn these on yourself")
                    .opsekFont(.titleSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
            }

            Text("These protections cannot be switched on automatically. Open System Settings and turn each one on.")
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            manualRow(
                icon: "lock.laptopcomputer",
                title: "FileVault",
                detail: "Encrypts your disk so a lost or stolen Mac stays private. Keep the recovery key somewhere safe.",
                urlString: "https://support.apple.com/guide/mac-help/protect-data-on-your-mac-with-filevault-mh11785/mac"
            )
            manualRow(
                icon: "shield.lefthalf.filled",
                title: "Lockdown Mode",
                detail: "Extra protection against advanced, targeted attacks. Restart your Mac after turning it on.",
                urlString: "https://support.apple.com/en-us/105120"
            )
            manualRow(
                icon: "lock.display",
                title: "Require password on wake",
                detail: "Ask for your password immediately after sleep or the screen saver. macOS does not let a tool set this for you. Turn it on in System Settings, Lock Screen.",
                urlString: "https://support.apple.com/guide/mac-help/mchlp2270/mac"
            )
            manualRow(
                icon: "icloud.fill",
                title: "Advanced Data Protection",
                detail: "End to end encryption for your iCloud data, so only you can read it.",
                urlString: "https://support.apple.com/en-us/108756"
            )
        }
        .padding(OpsekSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.accentWash)
        )
    }

    private func manualRow(icon: String, title: String, detail: String, urlString: String) -> some View {
        HStack(alignment: .top, spacing: OpsekSpacing.md) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(OpsekColors.accent)
                .frame(width: 22)
                .padding(.top, 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text(title)
                    .opsekFont(.labelMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text(detail)
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let url = URL(string: urlString) {
                    Link(destination: url) {
                        HStack(spacing: OpsekSpacing.xxs) {
                            Text("How to turn it on")
                            Image(systemName: "arrow.up.right.square")
                                .accessibilityHidden(true)
                        }
                        .opsekFont(.caption)
                        .foregroundStyle(OpsekColors.accent)
                    }
                    .accessibilityLabel(Text("How to turn on \(title)"))
                }
            }
            Spacer(minLength: 0)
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

