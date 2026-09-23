import SwiftUI
import Domain
import DesignSystem
import Localization
import SharedFeatureUI

/// Restore points screen, handoff layout: a stats strip (last saved,
/// count, disk usage) with the Create CTA, Purge all and a "what is this"
/// entry point, then a timeline card whose head is the current system state
/// and whose rows are the saved points, ending with the on-disk location.
/// Every confirmation renders as an in-window modal over the blurred page.
public struct SnapshotsView: View {
    @StateObject private var viewModel: SnapshotsViewModel
    @State private var pendingRestore: Snapshot?
    @State private var pendingDelete: Snapshot?
    @State private var showingPurgeConfirm = false
    @State private var showingInfo = false

    public init(viewModel: SnapshotsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                statsCard

                if let msg = viewModel.actionMessage ?? viewModel.purgeMessage {
                    noticeBanner(msg)
                }
                if let err = viewModel.loadError ?? viewModel.restoreError {
                    errorBanner(err)
                }

                timelineCard
            }
            .padding(OpsekSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opsekOverlayScrollers()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OpsekColors.background)
        .announcesError(viewModel.restoreError)
        .announcesError(viewModel.loadError)
        .task {
            // Refresh on every appearance so a restore point created by an
            // Apply on another tab shows up on return.
            await viewModel.refresh()
        }
        .opsekModal(item: $pendingRestore) { snapshot in
            RestoreConfirmationSheet(
                snapshot: snapshot,
                onCancel: { pendingRestore = nil },
                onConfirm: {
                    pendingRestore = nil
                    Task { await viewModel.restore(snapshot) }
                }
            )
        }
        .opsekModal(item: $pendingDelete) { snapshot in
            DeletePointConfirmationSheet(
                snapshot: snapshot,
                onCancel: { pendingDelete = nil },
                onDelete: {
                    pendingDelete = nil
                    Task { await viewModel.delete(snapshot) }
                }
            )
        }
        .opsekModal(isPresented: $showingPurgeConfirm) {
            PurgeAllConfirmationSheet(
                count: viewModel.snapshots.count,
                onCancel: { showingPurgeConfirm = false },
                onDeleteAll: {
                    showingPurgeConfirm = false
                    Task { await viewModel.purgeAllSnapshots() }
                }
            )
        }
        .opsekModal(isPresented: $showingInfo) {
            RestorePointInfoSheet(onDone: { showingInfo = false })
        }
        .opsekModal(item: $viewModel.restoreResult) { result in
            OperationResultSheet(result: result) {
                viewModel.dismissRestoreResult()
            }
        }
    }

    // MARK: - Stats strip

    private var statsCard: some View {
        HStack(spacing: 0) {
            stat(value: lastSavedValue.value, unit: lastSavedValue.unit, label: String(localized: L.Snapshots.Stat.lastSaved))
            statDivider
            stat(value: "\(viewModel.snapshots.count)", unit: nil, label: String(localized: L.Snapshots.Stat.restorePoints))
            statDivider
            stat(value: diskUsage.value, unit: diskUsage.unit, label: String(localized: L.Snapshots.Stat.onDiskUsage))

            Spacer(minLength: OpsekSpacing.lg)

            HStack(spacing: OpsekSpacing.md) {
                if !viewModel.snapshots.isEmpty && !viewModel.isRestoring {
                    PurgeAllButton(isPurging: viewModel.isPurging) { showingPurgeConfirm = true }
                }
                PrimaryButton(viewModel.isCreatingSnapshot ? String(localized: L.Snapshots.creating) : String(localized: L.Snapshots.create)) {
                    Task { await viewModel.createSnapshotNow() }
                }
                .disabled(viewModel.isCreatingSnapshot || viewModel.isRestoring)
                .help(String(localized: L.Snapshots.createHelp))

                InfoIconButton { showingInfo = true }
            }
            .padding(.trailing, 18)
        }
        .background(cardBackground)
    }

    /// Radius-12 elevated card with the 1pt line10 border, shared by the
    /// stats strip and the timeline.
    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
            .fill(OpsekColors.surfaceElevated)
            .overlay(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                    .stroke(OpsekColors.border, lineWidth: 1)
            )
    }

    private var statDivider: some View {
        Rectangle()
            .fill(OpsekColors.line08)
            .frame(width: 1)
            .padding(.vertical, 14)
    }

    private func stat(value: String, unit: String?, label: String) -> some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.xs) {
                Text(value)
                    .opsekNumeral(30)
                    .tracking(-0.75)
                    .monospacedDigit()
                    .foregroundStyle(OpsekColors.accent)
                if let unit {
                    Text(unit)
                        .opsekFont(.mono)
                        .foregroundStyle(OpsekColors.t45)
                }
            }
            Text(label)
                .kicker()
                .foregroundStyle(OpsekColors.t45)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(label): \(value) \(unit ?? "")"))
    }

    /// Big value plus small unit for the "Last saved" stat. Mirrors the
    /// handoff's `relTime`: rounded minutes, then rounded hours, then
    /// rounded days; "now" under a minute, "-" when nothing is saved.
    private var lastSavedValue: (value: String, unit: String?) {
        guard let latest = viewModel.snapshots.map(\.timestamp).max() else {
            return ("-", nil)
        }
        let minutes = max(0, Int((Date().timeIntervalSince(latest) / 60).rounded()))
        if minutes < 1 { return (String(localized: L.Snapshots.Stat.now), nil) }
        if minutes < 60 { return ("\(minutes)", String(localized: L.Snapshots.Stat.minAgo)) }
        let hours = Int((Double(minutes) / 60).rounded())
        if hours < 24 { return ("\(hours)", String(localized: L.Snapshots.Stat.hAgo)) }
        return ("\(Int((Double(hours) / 24).rounded()))", String(localized: L.Snapshots.Stat.dAgo))
    }

    private var diskUsage: (value: String, unit: String?) {
        let bytes = viewModel.snapshots.map(\.totalSizeBytes).reduce(0, +)
        let parts = Self.handoffSize(bytes).split(separator: " ")
        guard parts.count == 2 else { return (Self.handoffSize(bytes), nil) }
        return (String(parts[0]), String(parts[1]))
    }

    /// The handoff's `fmtSize`: one-decimal MB at 1 MB and up, rounded KB
    /// below (963584 bytes -> "941 KB"). Deliberately not
    /// `ByteCountFormatter`, whose units would not match the handoff.
    static func handoffSize(_ bytes: Int64) -> String {
        if bytes >= 1_048_576 {
            return String(format: "%.1f MB", Double(bytes) / 1_048_576)
        }
        return "\(Int((Double(bytes) / 1024).rounded())) KB"
    }

    // MARK: - Timeline

    private var timelineCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            currentStateRow
            ForEach(viewModel.snapshots) { snapshot in
                TimelineSnapshotRow(
                    snapshot: snapshot,
                    isLast: snapshot.id == viewModel.snapshots.last?.id,
                    isBusy: viewModel.isRestoring,
                    onRestore: { pendingRestore = snapshot },
                    onReveal: { NSWorkspace.shared.activateFileViewerSelecting([snapshot.id]) },
                    onDelete: { pendingDelete = snapshot }
                )
            }
            if viewModel.snapshots.isEmpty {
                Text(String(localized: L.Snapshots.empty))
                    .opsekFont(.bodyMedium)
                    .foregroundStyle(OpsekColors.t55)
                    .padding(.leading, 27)
                    .padding(.top, 2)
                    .padding(.bottom, 16)
            }
            locationFooter
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(cardBackground)
    }

    /// Timeline head: the live system, with a spinner while a restore
    /// writes settings back. The vertical thread starts under the node and
    /// only shows when points exist below it.
    private var currentStateRow: some View {
        HStack(spacing: 14) {
            anchorNode
            VStack(alignment: .leading, spacing: 1) {
                Text(String(localized: L.Snapshots.currentState))
                    .opsekFont(.labelMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text(viewModel.snapshots.count == 1
                     ? String(localized: L.Snapshots.behindOne)
                     : String(localized: L.Snapshots.behindOther(viewModel.snapshots.count)))
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.t45)
            }
            Spacer()
            if viewModel.isRestoring {
                HStack(spacing: 9) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(OpsekColors.accent)
                    Text(String(localized: L.Snapshots.restoring))
                        .opsekFont(.monoSmall)
                        .tracking(0.8)
                        .foregroundStyle(OpsekColors.t55)
                }
            }
        }
        .padding(.vertical, 13)
        .overlay(alignment: .topLeading) {
            Rectangle()
                .fill(viewModel.snapshots.isEmpty ? Color.clear : OpsekColors.line12)
                .frame(width: 1.5)
                .padding(.leading, 6)
                .padding(.top, 34)
        }
        .accessibilityElement(children: .combine)
    }

    /// The 13px accent node with its double ring: a static 3px halo at 18%
    /// plus the pulsing 1.5px ring. The pulse is masked while a restore is
    /// running, like the handoff.
    private var anchorNode: some View {
        Circle()
            .fill(OpsekColors.accent)
            .frame(width: 13, height: 13)
            .overlay(
                Circle()
                    .strokeBorder(OpsekColors.accent.opacity(0.18), lineWidth: 3)
                    .frame(width: 19, height: 19)
            )
            .overlay {
                if !viewModel.isRestoring {
                    Circle()
                        .strokeBorder(OpsekColors.accent.opacity(0.5), lineWidth: 1.5)
                        .frame(width: 19, height: 19)
                        .modifier(PulseRing())
                }
            }
            .accessibilityHidden(true)
    }

    private var locationFooter: some View {
        HStack(spacing: OpsekSpacing.sm) {
            Image(systemName: "folder")
                .opsekFont(.iconSmall)
                .foregroundStyle(OpsekColors.t45)
                .accessibilityHidden(true)
            Text("/var/backups/macos_hardening/")
                .opsekFont(.monoSmall)
                .tracking(0.4)
                .foregroundStyle(OpsekColors.t45)
                .textSelection(.enabled)
        }
        .padding(.top, 11)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(Rectangle().fill(OpsekColors.line07).frame(height: 1), alignment: .top)
    }

    // MARK: - Banners

    private func noticeBanner(_ message: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: "checkmark.circle")
                .opsekFont(.iconMedium)
                .foregroundStyle(OpsekColors.success)
                .accessibilityHidden(true)
            Text(message)
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.t65)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.banner, style: .continuous)
                .fill(OpsekColors.success.opacity(0.09))
        )
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "exclamationmark.circle")
                .opsekFont(.iconMedium)
                .foregroundStyle(OpsekColors.danger)
                .accessibilityHidden(true)
            Text(message)
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.danger)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.banner, style: .continuous)
                .fill(OpsekColors.danger.opacity(0.08))
        )
    }
}

/// The anchor node's pulsing ring: 2s ease-in-out, opacity .45 -> 1 and
/// scale 1 -> 1.15, the handoff's `opkPulse` keyframes. Stays put at full
/// opacity when Reduce Motion is on.
private struct PulseRing: ViewModifier {
    @State private var pulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(pulsing ? 1 : 0.45)
            .scaleEffect(pulsing ? 1.15 : 1)
            .animation(
                reduceMotion ? nil : .easeInOut(duration: 2).repeatForever(autoreverses: true),
                value: pulsing
            )
            .onAppear { pulsing = true }
    }
}

/// Round 32px "?" affordance for the restore point explainer. Plain until
/// hovered, then a fill06 wash with ink glyph; never competes with the CTA.
private struct InfoIconButton: View {
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "questionmark.circle")
                .opsekFont(.iconMedium)
                .foregroundStyle(isHovering ? OpsekColors.textPrimary : OpsekColors.t45)
                .frame(width: 32, height: 32)
                .background(Circle().fill(isHovering ? OpsekColors.fill06 : Color.clear))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .help(String(localized: L.Snapshots.Info.title))
        .accessibilityLabel(Text(String(localized: L.Snapshots.Info.title)))
    }
}

/// Text-only destructive affordance on the stats strip: quiet danger at
/// 75%, full danger on hover, no chrome at all.
private struct PurgeAllButton: View {
    let isPurging: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(String(localized: L.Snapshots.purgeAll), action: action)
            .buttonStyle(.plain)
            .focusable(false)
            .opsekFont(.labelSmall)
            .foregroundStyle(OpsekColors.danger.opacity(isHovering ? 1 : 0.75))
            .onHover { isHovering = $0 }
            .animation(.easeOut(duration: 0.15), value: isHovering)
            .disabled(isPurging)
            .help(String(localized: L.Snapshots.purgeAllHelp))
    }
}

/// The handoff's mono pill: 9px JetBrains Mono semibold, uppercase, .1em
/// tracking, 2x8 padding. Neutral (Manual) is line07/t55; warning
/// (Before …, No rollback) is the 14% accent wash with the warn fg.
private struct SnapshotChip: View {
    enum Tone {
        case neutral, warning
    }

    private static let font = OpsekFontStyle(
        size: 9,
        weight: .semibold,
        design: .monospaced,
        relativeTo: .caption2
    )

    let text: String
    let tone: Tone

    init(_ text: String, tone: Tone) {
        self.text = text
        self.tone = tone
    }

    var body: some View {
        Text(text)
            .opsekFont(Self.font)
            .textCase(.uppercase)
            .tracking(0.9)
            .foregroundStyle(tone == .warning ? OpsekColors.warning : OpsekColors.t55)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(tone == .warning ? OpsekColors.accent.opacity(0.14) : OpsekColors.line07)
            )
    }
}

/// 32pt round icon button on timeline rows. Standard: muted glyph, fill06 +
/// ink on hover. Destructive: quiet danger at 65%, danger wash + full
/// danger on hover, the handoff's trash affordance.
private struct TimelineIconButton: View {
    let systemName: String
    let help: String
    var destructive = false
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .opsekFont(.iconMedium)
                .foregroundStyle(foreground)
                .frame(width: 32, height: 32)
                .background(Circle().fill(background))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .help(help)
        .accessibilityLabel(Text(help))
    }

    private var foreground: Color {
        if destructive {
            return isHovering ? OpsekColors.danger : OpsekColors.danger.opacity(0.65)
        }
        return isHovering ? OpsekColors.textPrimary : OpsekColors.t45
    }

    private var background: Color {
        guard isHovering else { return .clear }
        return destructive ? OpsekColors.danger.opacity(0.1) : OpsekColors.fill06
    }
}

/// One saved point on the timeline: node + connector thread, 12-hour date
/// title with an optional origin chip, meta line (folder name, change
/// count, size), then Restore / reveal / delete actions. Non-restorable
/// points carry the amber "No rollback" chip and a disabled Restore.
private struct TimelineSnapshotRow: View {
    let snapshot: Snapshot
    let isLast: Bool
    let isBusy: Bool
    let onRestore: () -> Void
    let onReveal: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 9) {
                    Text(Self.dateFormatter.string(from: snapshot.timestamp))
                        .opsekFont(.labelMedium)
                        .foregroundStyle(OpsekColors.textPrimary)
                    if let chip = kindChip {
                        SnapshotChip(chip.text, tone: chip.tone)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(snapshot.id.lastPathComponent)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(" · \(changeCountLabel) · \(SnapshotsView.handoffSize(snapshot.totalSizeBytes))")
                        .lineLimit(1)
                        .layoutPriority(1)
                }
                .opsekFont(.monoSmall)
                .foregroundStyle(OpsekColors.t45)
            }

            Spacer()

            HStack(spacing: OpsekSpacing.sm) {
                if !snapshot.isRestorable {
                    SnapshotChip(String(localized: L.Snapshots.noRollback), tone: .warning)
                        .help(String(localized: L.Snapshots.noRollbackHelp))
                }
                SecondaryButton(String(localized: L.Snapshots.restore), size: .sm, action: onRestore)
                    .disabled(!snapshot.isRestorable || isBusy)
                TimelineIconButton(systemName: "folder", help: String(localized: L.Snapshots.showInFinder), action: onReveal)
                TimelineIconButton(systemName: "trash", help: String(localized: L.Snapshots.deleteHelp), destructive: true, action: onDelete)
                    .disabled(isBusy)
            }
        }
        .padding(.leading, 27)
        .padding(.vertical, 13)
        .overlay(alignment: .topLeading) { thread }
        .overlay(alignment: .leading) { node }
        .accessibilityElement(children: .contain)
    }

    /// Handoff row date, 12-hour clock: "Jul 8, 2026 at 6:20 PM".
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.dateFormat = "MMM d, yyyy 'at' h:mm a"
        return formatter
    }()

    /// Vertical connector behind the node. On the last row it stops at the
    /// node centre (handoff: `bottom: 50%`), everywhere else it runs through.
    private var thread: some View {
        VStack(spacing: 0) {
            Rectangle().fill(OpsekColors.line12)
            Rectangle().fill(isLast ? Color.clear : OpsekColors.line12)
        }
        .frame(width: 1.5)
        .padding(.leading, 6)
        .accessibilityHidden(true)
    }

    private var node: some View {
        Circle()
            .fill(OpsekColors.surfaceElevated)
            .overlay(Circle().strokeBorder(nodeColor, lineWidth: 1.5))
            .frame(width: 9, height: 9)
            .padding(.leading, 2.5)
            .accessibilityHidden(true)
    }

    private var nodeColor: Color {
        snapshot.isRestorable ? OpsekColors.accent : OpsekColors.line28
    }

    /// Which flow produced this point. The "Before" chips warn that applying
    /// hardening came right after, so restoring undoes that run. Uppercase
    /// is applied by the chip itself, like the handoff's CSS.
    private var kindChip: (text: String, tone: SnapshotChip.Tone)? {
        switch snapshot.kind {
        case .manual: return (String(localized: L.Snapshots.Kind.manual), .neutral)
        case .recommended: return (String(localized: L.Snapshots.Kind.beforeRecommended), .warning)
        case .strict: return (String(localized: L.Snapshots.Kind.beforeStrict), .warning)
        case .custom: return (String(localized: L.Snapshots.Kind.beforeCustom), .warning)
        case nil: return nil
        }
    }

    private var changeCountLabel: String {
        snapshot.fileCount == 1
            ? String(localized: L.Snapshots.changesOne)
            : String(localized: L.Snapshots.changesOther(snapshot.fileCount))
    }
}
