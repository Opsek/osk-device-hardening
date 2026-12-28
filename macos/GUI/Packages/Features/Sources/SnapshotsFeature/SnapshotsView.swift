import SwiftUI
import Domain
import DesignSystem
import Localization
import SharedFeatureUI

/// Restore points screen, in the handoff layout. A stats strip carries the
/// Create CTA, Purge all and a "what is this" entry point. A timeline card
/// runs from the current system state through the saved points to the
/// on-disk location. Every confirmation renders as an in-window modal over
/// the blurred page.
public struct SnapshotsView: View {
    @Environment(\.opsekUIScale) private var uiScale
    @StateObject private var viewModel: SnapshotsViewModel
    @State private var pendingRestore: Snapshot?
    @State private var pendingDelete: Snapshot?
    @State private var showingPurgeConfirm = false
    @State private var showingInfo = false

    public init(viewModel: SnapshotsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    public var body: some View {
        OpsekPageScrollView {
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
            .padding(.top, OpsekSpacing.lg)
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
        ViewThatFits(in: .horizontal) {
            HStack(spacing: OpsekSpacing.lg) {
                stats
                Spacer(minLength: 0)
                actions
            }
            VStack(alignment: .trailing, spacing: 0) {
                stats.frame(maxWidth: .infinity, alignment: .leading)
                actions.padding(.bottom, OpsekSpacing.md)
            }
        }
        .opsekPanel()
    }

    private var stats: some View {
        HStack(spacing: 0) {
            stat(value: lastSavedValue.value, unit: lastSavedValue.unit, label: String(localized: L.Snapshots.Stat.lastSaved))
            statDivider
            stat(value: "\(viewModel.snapshots.count)", unit: nil, label: String(localized: L.Snapshots.Stat.restorePoints))
            statDivider
            stat(value: diskUsage.value, unit: diskUsage.unit, label: String(localized: L.Snapshots.Stat.onDiskUsage))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var actions: some View {
        HStack(spacing: OpsekSpacing.sm * uiScale) {
            InfoIconButton { showingInfo = true }
            if !viewModel.snapshots.isEmpty && !viewModel.isRestoring {
                PurgeAllButton(isPurging: viewModel.isPurging || viewModel.isCreatingSnapshot) { showingPurgeConfirm = true }
            }
            OpsekButton(
                .tinted, String(localized: viewModel.isCreatingSnapshot ? L.Snapshots.creating : L.Snapshots.create),
                systemImage: "plus", size: .sm
            ) {
                Task { await viewModel.createSnapshotNow() }
            }
            .disabled(viewModel.isCreatingSnapshot || viewModel.isRestoring || viewModel.isPurging)
            .help(String(localized: L.Snapshots.createHelp))
        }
        .padding(.trailing, OpsekSpacing.lg * uiScale)
        .fixedSize()
    }

    private var statDivider: some View {
        Rectangle()
            .fill(OpsekColors.divider)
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
                        .foregroundStyle(OpsekColors.textSecondary)
                }
            }
            Text(label)
                .opsekFont(.bodyEmphasis)
                .foregroundStyle(OpsekColors.textSecondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(label): \(value) \(unit ?? "")"))
    }

    /// Big value plus small unit for the "Last saved" stat. Mirrors the
    /// handoff's `relTime`.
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

    static func displayDate(_ date: Date, locale: Locale = .current) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale))
    }

    /// Keep the original binary thresholds and precision while localizing the units.
    static func handoffSize(_ bytes: Int64, locale: Locale = .current) -> String {
        let megabytes = bytes >= 1_048_576
        let amount = Double(bytes) / (megabytes ? 1_048_576 : 1024)
        let number = amount.formatted(.number.locale(locale).precision(.fractionLength(megabytes ? 1 : 0)))
        let unit: UnitInformationStorage = megabytes ? .megabytes : .kilobytes
        let formatter = MeasurementFormatter()
        formatter.locale = locale
        formatter.unitOptions = .providedUnit
        formatter.unitStyle = .short
        return "\(number) \(formatter.string(from: unit))"
    }

    // MARK: - Timeline

    private var timelineCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            currentStateRow
            ForEach(viewModel.snapshots) { snapshot in
                TimelineSnapshotRow(
                    snapshot: snapshot,
                    isLast: snapshot.id == viewModel.snapshots.last?.id,
                    isBusy: viewModel.isRestoring || viewModel.isPurging,
                    onRestore: { pendingRestore = snapshot },
                    onReveal: { NSWorkspace.shared.activateFileViewerSelecting([snapshot.id]) },
                    onDelete: { pendingDelete = snapshot }
                )
            }
            if viewModel.snapshots.isEmpty {
                Text(String(localized: L.Snapshots.empty))
                    .opsekFont(.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
                    .padding(.leading, 27)
                    .padding(.top, 2)
                    .padding(.bottom, 16)
            }
            locationFooter
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 6)
        .opsekPanel()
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
                if !viewModel.snapshots.isEmpty {
                    Text(viewModel.snapshots.count == 1
                         ? String(localized: L.Snapshots.behindOne)
                         : String(localized: L.Snapshots.behindOther(viewModel.snapshots.count)))
                        .opsekFont(.caption)
                        .foregroundStyle(OpsekColors.textSecondary)
                }
            }
            Spacer()
            if viewModel.isRestoring {
                HStack(spacing: 9) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(OpsekColors.accent)
                    Text(String(localized: L.Snapshots.restoring))
                        .opsekFont(.caption)
                        .tracking(0.8)
                        .foregroundStyle(OpsekColors.textSecondary)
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

    /// Accent node with a static halo and a pulsing ring. The pulse is
    /// hidden while a restore runs, like the handoff.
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
                .foregroundStyle(OpsekColors.textSecondary)
                .accessibilityHidden(true)
            Text("/var/backups/macos_hardening/")
                .opsekFont(.caption)
                .tracking(0.4)
                .foregroundStyle(OpsekColors.textSecondary)
                .textSelection(.enabled)
        }
        .padding(.top, 11)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(Rectangle().fill(OpsekColors.divider).frame(height: 1), alignment: .top)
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

/// The anchor node's pulsing ring, the handoff's `opkPulse` keyframes.
/// Stays put at full opacity when Reduce Motion is on.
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

/// Round "?" affordance for the restore point explainer. It stays plain
/// until hovered, so it never competes with the CTA.
private struct InfoIconButton: View {
    @Environment(\.opsekUIScale) private var scale
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "questionmark.circle")
                .opsekFont(.iconMedium)
                .foregroundStyle(isHovering ? OpsekColors.textPrimary : OpsekColors.textSecondary)
                .frame(width: 32 * scale, height: 32 * scale)
                .background(Circle().fill(isHovering ? OpsekColors.fill06 : Color.clear))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .help(String(localized: L.Snapshots.Info.title))
        .accessibilityLabel(Text(String(localized: L.Snapshots.Info.title)))
    }
}

struct PurgeAllButton: View {
    let isPurging: Bool
    let action: () -> Void

    var body: some View {
        Button(role: .destructive, action: action) {
            Label {
                Text(L.Snapshots.purgeAll)
            } icon: {
                Image(systemName: "trash").opsekFont(.iconSmall)
            }
        }
        .buttonStyle(OpsekButtonStyle(.destructiveOutline, size: .sm))
        .disabled(isPurging)
        .help(String(localized: L.Snapshots.purgeAllHelp))
    }
}

/// Keep the destructive tint local to the row being interacted with.
struct TimelineIconButton: View {
    let systemName: String
    let help: String
    var destructive = false
    let action: () -> Void
    @State private var isHovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Symbol(name: systemName, destructive: destructive, hovering: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: isHovering)
        .help(help)
        .accessibilityLabel(Text(help))
    }

    private struct Symbol: View {
        let name: String
        let destructive: Bool
        let hovering: Bool
        @Environment(\.isFocused) private var focused
        @Environment(\.opsekUIScale) private var scale

        var body: some View {
            let active = hovering || focused
            let tint = destructive ? OpsekColors.danger : OpsekColors.textPrimary
            let idle = destructive ? OpsekColors.textPrimary : OpsekColors.textSecondary
            let wash = destructive ? OpsekColors.danger.opacity(0.1) : OpsekColors.fill06
            Image(systemName: name)
                .opsekFont(.iconMedium)
                .foregroundStyle(active ? tint : idle)
                .frame(width: 32 * scale, height: 32 * scale)
                .background(Circle().fill(active ? wash : Color.clear))
                .contentShape(Circle())
        }
    }
}

/// One saved point on the timeline. Non-restorable points carry the amber
/// "No rollback" chip and a disabled Restore.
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
                    Text(SnapshotsView.displayDate(snapshot.timestamp))
                        .opsekFont(.labelMedium)
                        .foregroundStyle(OpsekColors.textPrimary)
                    if let chip = kindChip {
                        Text(chip.text)
                            .opsekStatusLabel(foreground: chip.color, background: chip.wash)
                            .fixedSize()
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(snapshot.id.lastPathComponent)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(" · \(savedItemCountLabel) · \(SnapshotsView.handoffSize(snapshot.totalSizeBytes))")
                        .lineLimit(1)
                        .layoutPriority(1)
                }
                .opsekFont(.caption)
                .foregroundStyle(OpsekColors.textSecondary)
            }

            Spacer()

            HStack(spacing: OpsekSpacing.sm) {
                if !snapshot.isRestorable {
                    Text(L.Snapshots.noRollback)
                        .opsekStatusLabel(foreground: OpsekColors.warning, background: OpsekColors.accent.opacity(0.1))
                        .fixedSize()
                        .help(String(localized: L.Snapshots.noRollbackHelp))
                }
                OpsekButton(.secondary, String(localized: L.Snapshots.restore), size: .sm, action: onRestore)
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

    /// Vertical connector behind the node. On the last row it stops at the
    /// node centre (handoff: `bottom: 50%`). On every other row it runs
    /// through.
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
    /// hardening came right after, so restoring undoes that run.
    private var kindChip: (text: LocalizedStringResource, color: Color, wash: Color)? {
        let before = (color: OpsekColors.warning, wash: OpsekColors.accent.opacity(0.1))
        switch snapshot.kind {
        case .manual: return (L.Snapshots.Kind.manual, OpsekColors.textSecondary, OpsekColors.line07)
        case .recommended: return (L.Snapshots.Kind.beforeRecommended, before.color, before.wash)
        case .strict: return (L.Snapshots.Kind.beforeStrict, before.color, before.wash)
        case .custom: return (L.Snapshots.Kind.beforeCustom, before.color, before.wash)
        case nil: return nil
        }
    }

    private var savedItemCountLabel: String {
        snapshot.fileCount == 1
            ? String(localized: L.Snapshots.changesOne)
            : String(localized: L.Snapshots.changesOther(snapshot.fileCount))
    }
}
