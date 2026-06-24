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
        ScrollView {
            VStack(alignment: .leading, spacing: OpsekSpacing.xl) {
                header
                stateSection
                if let summary = viewModel.summary {
                    tilesSection(summary: summary)
                }
                actionsSection
                if viewModel.auditOutput != nil {
                    manualProtectionsCard
                }
                if viewModel.isApplying || !viewModel.applyLog.isEmpty {
                    applyOutputSection
                }
            }
            .padding(OpsekSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OpsekColors.background)
        .announcesError(viewModel.auditError)
        .announcesError(viewModel.applyError)
        // No auto-task here. Nothing privileged ever runs without an
        // explicit user click. The audit, the apply, and the snapshot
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
        .sheet(item: $detailLevel) { level in
            DetailedResultsSheet(
                level: level,
                results: viewModel.summary?.results ?? [],
                onDismiss: { detailLevel = nil }
            )
        }
        .alert(viewModel.completionTitle, isPresented: $viewModel.showCompletion) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.completionMessage)
        }
        // Full-screen overlay while the elevated apply runs. macOS returns the
        // privileged step's output only when it finishes, so there is no live
        // percentage; a clear blocking indicator is the honest way to show the
        // app is working and to stop the user from clicking elsewhere meanwhile.
        .overlay {
            if viewModel.isApplying {
                applyingOverlay
            }
        }
    }

    private var applyingOverlay: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
            VStack(spacing: OpsekSpacing.lg) {
                ProgressView()
                    .controlSize(.large)
                    .tint(OpsekColors.accent)
                VStack(spacing: OpsekSpacing.xs) {
                    Text("Applying hardening")
                        .font(OpsekTypography.titleSmall)
                        .foregroundStyle(OpsekColors.textPrimary)
                    Text("This can take up to a minute. Please keep the app open.")
                        .font(OpsekTypography.bodyMedium)
                        .foregroundStyle(OpsekColors.textSecondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(OpsekSpacing.xxl)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                    .fill(OpsekColors.surfaceElevated)
            )
            .shadow(radius: 30)
        }
        .transition(.opacity)
        .accessibilityElement(children: .combine)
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

    /// Header copy is intentionally jargon-light. "Audit" and "hardening"
    /// are dropped from the surface; they still appear inside the actions
    /// card where they have context. The Run button only appears once the
    /// user has audited at least once, so the empty-state CTA in the
    /// score area is the unambiguous starting point on first open.
    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text("Your Mac security at a glance")
                    .font(OpsekTypography.titleLarge)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("See how your Mac is configured, then improve it in one click.")
                    .font(OpsekTypography.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
            }
            Spacer()
            if viewModel.auditOutput != nil {
                PrimaryButton(
                    "Re-run check",
                    systemImage: "arrow.clockwise"
                ) {
                    Task { await viewModel.refreshAudit() }
                }
                .disabled(viewModel.isAuditing)
            }
        }
    }

    /// Center stage. Behaves as a three-way:
    ///   - empty: invite the user to run their first check (hero CTA)
    ///   - auditing: reassure with what's happening and how long it takes
    ///   - results present: show the score gauge and the band copy
    @ViewBuilder
    private var stateSection: some View {
        if viewModel.isAuditing {
            inProgressCard
        } else if viewModel.auditOutput == nil {
            emptyStateCard
        } else {
            scoreCard
        }
    }

    private var emptyStateCard: some View {
        VStack(spacing: OpsekSpacing.lg) {
            OpsekMark(size: 64)
                .padding(.top, OpsekSpacing.md)

            VStack(spacing: OpsekSpacing.sm) {
                Text("Get started: run a security check")
                    .font(OpsekTypography.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .multilineTextAlignment(.center)
                Text("Read-only. Takes about 15 seconds. We'll show you what's strong, what's missing, and what to fix.")
                    .font(OpsekTypography.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 520)
                    .fixedSize(horizontal: false, vertical: true)
            }

            PrimaryButton(
                "Run security check",
                systemImage: "shield.lefthalf.filled"
            ) {
                Task { await viewModel.refreshAudit() }
            }
            .disabled(viewModel.isAuditing)
            .padding(.bottom, OpsekSpacing.md)

            if let error = viewModel.auditError {
                Text(error)
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.danger)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(OpsekSpacing.xxl)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.accentWash)
        )
    }

    private var inProgressCard: some View {
        VStack(spacing: OpsekSpacing.md) {
            ProgressView()
                .controlSize(.large)
                .padding(.top, OpsekSpacing.sm)
            Text("Running security checks…")
                .font(OpsekTypography.titleSmall)
                .foregroundStyle(OpsekColors.textPrimary)
            Text("Checking firewall, SSH, file permissions, system updates, and more. This is read-only and usually takes about 15 seconds.")
                .font(OpsekTypography.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 520)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(OpsekSpacing.xxl)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surface)
        )
    }

    private var scoreCard: some View {
        HStack(spacing: OpsekSpacing.xxl) {
            SecurityScoreGauge(score: viewModel.score, band: viewModel.scoreBand)
            VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
                Text(scoreHeadline)
                    .font(OpsekTypography.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text(scoreSubhead)
                    .font(OpsekTypography.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
                if let lastChecked = viewModel.lastAuditedAt {
                    VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                        Text("Last checked \(lastChecked, format: .relative(presentation: .named)).")
                            .font(OpsekTypography.caption)
                            .foregroundStyle(OpsekColors.textMuted)
                        Text("Changed a setting since then? Re-run the check to update your score.")
                            .font(OpsekTypography.caption)
                            .foregroundStyle(OpsekColors.textMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, OpsekSpacing.xxs)
                }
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

    private func tilesSection(summary: SecurityAuditSummary) -> some View {
        AuditStatusTiles(summary: summary) { level in
            detailLevel = level
        }
    }

    /// The hardening actions stay visible at all times so users see what
    /// the app can do, but the primary buttons are disabled until the
    /// first audit completes. This enforces the look-understand-act
    /// sequence without hiding the affordances entirely.
    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            HStack(alignment: .firstTextBaseline) {
                Text("Hardening actions")
                    .font(OpsekTypography.titleSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
                Spacer()
            }

            if !actionsUnlocked {
                actionsLockedHint
            }

            PrimaryButton(viewModel.recommendedButtonTitle, systemImage: "checkmark.shield") {
                Task { await viewModel.requestApply(profile: .recommended) }
            }
            .disabled(!actionsUnlocked || viewModel.isApplying)

            DisclosureGroup(isExpanded: $advancedExpanded) {
                VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
                    Text("Paranoid Mode applies the most restrictive profile. It can break workflows. Use only if you understand the trade-offs.")
                        .font(OpsekTypography.caption)
                        .foregroundStyle(OpsekColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    DangerButton(
                        viewModel.paranoidButtonTitle,
                        subtitle: "Maximum hardening. May break workflows.",
                        systemImage: "exclamationmark.shield.fill"
                    ) {
                        showingParanoidSheet = true
                    }
                    .disabled(!actionsUnlocked || viewModel.isApplying)
                }
                .padding(.top, OpsekSpacing.sm)
            } label: {
                Text("Advanced")
                    .font(OpsekTypography.labelMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
            }
            .tint(OpsekColors.textSecondary)

            HStack(alignment: .top, spacing: OpsekSpacing.xs) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(OpsekTypography.iconCaption)
                    .foregroundStyle(OpsekColors.textMuted)
                    .padding(.top, 2)
                    .accessibilityHidden(true)
                Text("Every Apply automatically creates a snapshot. You can restore at any time from the Snapshots tab.")
                    .font(OpsekTypography.caption)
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
                .font(OpsekTypography.bodyMedium)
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

    private var applyOutputSection: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            HStack {
                Text("Live output")
                    .font(OpsekTypography.titleSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
                Spacer()
            }
            if viewModel.isApplying, let progress = viewModel.applyProgress, progress > 0 {
                VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                    ProgressView(value: progress)
                        .tint(OpsekColors.accent)
                    if let label = viewModel.applyProgressLabel {
                        Text(label)
                            .font(OpsekTypography.caption)
                            .foregroundStyle(OpsekColors.textSecondary)
                            .monospacedDigit()
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Hardening progress"))
                .accessibilityValue(Text("\(Int(progress * 100)) percent"))
            } else if viewModel.isApplying {
                // macOS runs the privileged step through one elevated process that
                // returns its output only when it finishes, so there is no live
                // percentage until the end. Show an animated indeterminate bar and
                // say so, rather than a bar frozen at zero that looks stuck.
                VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                    HStack(spacing: OpsekSpacing.sm) {
                        ProgressView().controlSize(.small)
                        Text("Applying hardening. This can take up to a minute.")
                            .font(OpsekTypography.caption)
                            .foregroundStyle(OpsekColors.textSecondary)
                    }
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(OpsekColors.accent)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Applying hardening, please wait"))
            }
            LiveLogView(
                lines: viewModel.applyLog.isEmpty
                    ? [LogLine(id: 0, text: viewModel.isApplying ? "Working. The full log appears here when the run finishes." : "Waiting for output…", kind: .plain)]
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
                    .font(OpsekTypography.titleSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
            }

            Text("These three protections cannot be switched on automatically. Open System Settings and turn each one on.")
                .font(OpsekTypography.bodyMedium)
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
                    .font(OpsekTypography.labelMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text(detail)
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let url = URL(string: urlString) {
                    Link(destination: url) {
                        HStack(spacing: OpsekSpacing.xxs) {
                            Text("How to turn it on")
                            Image(systemName: "arrow.up.right.square")
                                .accessibilityHidden(true)
                        }
                        .font(OpsekTypography.caption)
                        .foregroundStyle(OpsekColors.accent)
                    }
                    .accessibilityLabel(Text("How to turn on \(title)"))
                }
            }
            Spacer(minLength: 0)
        }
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
        case .unknown: return "Click Run security check above to see how your Mac is configured. The check is read-only. Nothing on your system will change."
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

