import SwiftUI
import Domain
import DesignSystem
import SharedFeatureUI

/// Restore points screen, prototype layout: a stats card (last saved,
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
            VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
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

    // MARK: - Stats card

    private var statsCard: some View {
        HStack(spacing: 0) {
            stat(value: lastSavedValue.value, unit: lastSavedValue.unit, label: "Last saved")
            statDivider
            stat(value: "\(viewModel.snapshots.count)", unit: nil, label: "Restore points")
            statDivider
            stat(value: diskUsage.value, unit: diskUsage.unit, label: "On disk usage")

            Spacer(minLength: OpsekSpacing.lg)

            HStack(spacing: OpsekSpacing.md) {
                if !viewModel.snapshots.isEmpty && !viewModel.isRestoring {
                    Button("Purge all") { showingPurgeConfirm = true }
                        .buttonStyle(.plain)
                        .opsekFont(.labelSmall)
                        .foregroundStyle(OpsekColors.danger)
                        .disabled(viewModel.isPurging)
                        .help("Permanently deletes every restore point and its rollback script.")
                }
                PrimaryButton(
                    viewModel.isCreatingSnapshot ? "Creating…" : "Create a point",
                    systemImage: "plus"
                ) {
                    Task { await viewModel.createSnapshotNow() }
                }
                .disabled(viewModel.isCreatingSnapshot || viewModel.isRestoring)
                .help("Saves a restore point of your current settings without applying any hardening.")

                InfoIconButton { showingInfo = true }
            }
            .padding(.trailing, OpsekSpacing.lg)
        }
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
    }

    private var statDivider: some View {
        Rectangle()
            .fill(OpsekColors.border)
            .frame(width: 1)
            .padding(.vertical, OpsekSpacing.lg)
    }

    private func stat(value: String, unit: String?, label: String) -> some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.xs) {
                Text(value)
                    .font(.system(size: 30, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(OpsekColors.accent)
                if let unit {
                    Text(unit)
                        .opsekFont(.monoSmall)
                        .foregroundStyle(OpsekColors.textMuted)
                }
            }
            Text(label)
                .kicker()
                .foregroundStyle(OpsekColors.textMuted)
        }
        .padding(.horizontal, OpsekSpacing.xl)
        .padding(.vertical, OpsekSpacing.lg)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(label): \(value) \(unit ?? "")"))
    }

    /// Big value plus small unit for the "Last saved" stat: "now" under a
    /// minute, then minutes, hours or days. A lone "·" when nothing is saved.
    private var lastSavedValue: (value: String, unit: String?) {
        guard let latest = viewModel.snapshots.map(\.timestamp).max() else {
            return ("·", nil)
        }
        let seconds = max(0, Date().timeIntervalSince(latest))
        if seconds < 60 { return ("now", nil) }
        let minutes = Int(seconds / 60)
        if minutes < 60 { return ("\(minutes)", "min ago") }
        let hours = minutes / 60
        if hours < 24 { return ("\(hours)", "h ago") }
        return ("\(hours / 24)", "d ago")
    }

    private var diskUsage: (value: String, unit: String?) {
        let bytes = viewModel.snapshots.map(\.totalSizeBytes).reduce(0, +)
        guard bytes > 0 else { return ("0", "MB") }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        let parts = formatter.string(fromByteCount: bytes).split(separator: " ")
        guard parts.count == 2 else { return (formatter.string(fromByteCount: bytes), nil) }
        return (String(parts[0]), String(parts[1]))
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
                Text("No restore points yet. The next Apply saves one automatically.")
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.textSecondary)
                    .padding(.leading, 27)
                    .padding(.bottom, OpsekSpacing.lg)
            }
            locationFooter
        }
        .padding(.horizontal, OpsekSpacing.xl)
        .padding(.top, OpsekSpacing.sm)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
    }

    /// Timeline head: the live system, with a spinner while a restore
    /// writes settings back.
    private var currentStateRow: some View {
        HStack(spacing: OpsekSpacing.lg) {
            ZStack {
                Circle()
                    .stroke(OpsekColors.accent.opacity(0.2), lineWidth: 3)
                    .frame(width: 19, height: 19)
                Circle()
                    .fill(OpsekColors.accent)
                    .frame(width: 13, height: 13)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("Current system state")
                    .opsekFont(.labelSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text("now · \(viewModel.snapshots.count) restore point\(viewModel.snapshots.count == 1 ? "" : "s") behind it")
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.textMuted)
            }
            Spacer()
            if viewModel.isRestoring {
                HStack(spacing: OpsekSpacing.sm) {
                    ProgressView().controlSize(.small).tint(OpsekColors.accent)
                    Text("Restoring…")
                        .opsekFont(.monoSmall)
                        .foregroundStyle(OpsekColors.textSecondary)
                }
            }
        }
        .padding(.vertical, OpsekSpacing.md)
        .accessibilityElement(children: .combine)
    }

    private var locationFooter: some View {
        HStack(spacing: OpsekSpacing.sm) {
            Image(systemName: "folder")
                .opsekFont(.iconCaption)
                .foregroundStyle(OpsekColors.textMuted)
                .accessibilityHidden(true)
            Text("/var/backups/macos_hardening/")
                .opsekFont(.monoSmall)
                .foregroundStyle(OpsekColors.textMuted)
                .textSelection(.enabled)
        }
        .padding(.vertical, OpsekSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(Rectangle().fill(OpsekColors.divider).frame(height: 1), alignment: .top)
    }

    // MARK: - Banners

    private func noticeBanner(_ message: String) -> some View {
        HStack(spacing: OpsekSpacing.sm) {
            Image(systemName: "checkmark.circle")
                .opsekFont(.iconSmall)
                .foregroundStyle(OpsekColors.success)
                .accessibilityHidden(true)
            Text(message)
                .opsekFont(.caption)
                .foregroundStyle(OpsekColors.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(OpsekSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.success.opacity(0.09))
        )
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: OpsekSpacing.sm) {
            Image(systemName: "exclamationmark.circle")
                .foregroundStyle(OpsekColors.danger)
                .accessibilityHidden(true)
            Text(message)
                .opsekFont(.caption)
                .foregroundStyle(OpsekColors.danger)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(OpsekSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.danger.opacity(0.08))
        )
    }
}

/// Round 32px "?" affordance for the restore point explainer. Plain until
/// hovered, then a soft circular highlight; never competes with the CTA.
private struct InfoIconButton: View {
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "questionmark.circle")
                .opsekFont(.iconMedium)
                .foregroundStyle(isHovering ? OpsekColors.textSecondary : OpsekColors.textMuted)
                .frame(width: 32, height: 32)
                .background(Circle().fill(isHovering ? OpsekColors.surfaceOverlay : Color.clear))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .help("What is a restore point?")
        .accessibilityLabel(Text("What is a restore point?"))
    }
}

/// One saved point on the timeline: node + connector line, date title with
/// an optional origin chip, meta line (folder name, change count, size),
/// then Restore / reveal / delete actions. Non-restorable points carry the
/// amber "No rollback" chip and a disabled Restore.
private struct TimelineSnapshotRow: View {
    let snapshot: Snapshot
    let isLast: Bool
    let isBusy: Bool
    let onRestore: () -> Void
    let onReveal: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: OpsekSpacing.lg) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: OpsekSpacing.sm) {
                    Text(snapshot.timestamp, format: .dateTime.month(.abbreviated).day().year().hour().minute())
                        .opsekFont(.labelSmall)
                        .foregroundStyle(OpsekColors.textPrimary)
                    if let chip = kindChip {
                        StatusBadge(chip.text, level: chip.level, compact: true)
                    }
                }
                Text(metaLine)
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.textMuted)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.leading, 27)
            .overlay(alignment: .leading) { timelineDecoration }

            Spacer()

            HStack(spacing: OpsekSpacing.sm) {
                if !snapshot.isRestorable {
                    StatusBadge("No rollback", level: .warning, compact: true)
                        .help("This point has no rollback script (usually a dry-run). It cannot be restored.")
                }
                SecondaryButton("Restore", action: onRestore)
                    .disabled(!snapshot.isRestorable || isBusy)
                iconButton("folder", help: "Show in Finder", action: onReveal)
                iconButton("trash", help: "Delete this restore point", tint: OpsekColors.danger, action: onDelete)
                    .disabled(isBusy)
            }
        }
        .padding(.vertical, OpsekSpacing.md)
        .accessibilityElement(children: .contain)
    }

    /// Which flow produced this point. The "Before" chips warn that applying
    /// hardening came right after, so restoring undoes that run.
    private var kindChip: (text: String, level: StatusBadge.Level)? {
        switch snapshot.kind {
        case .manual: return ("Manual", .neutral)
        case .recommended: return ("Before Recommended", .warning)
        case .strict: return ("Before Strict", .warning)
        case .custom: return ("Before custom set", .warning)
        case nil: return nil
        }
    }

    private var metaLine: String {
        var parts = [snapshot.id.lastPathComponent]
        if snapshot.fileCount > 0 {
            parts.append("\(snapshot.fileCount) change\(snapshot.fileCount == 1 ? "" : "s")")
        }
        if snapshot.totalSizeBytes > 0 {
            parts.append(ByteCountFormatter.string(fromByteCount: snapshot.totalSizeBytes, countStyle: .file))
        }
        return parts.joined(separator: " · ")
    }

    private var timelineDecoration: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(OpsekColors.border)
                .frame(width: 1.5)
            Circle()
                .fill(OpsekColors.surfaceElevated)
                .overlay(Circle().strokeBorder(nodeColor, lineWidth: 1.5))
                .frame(width: 9, height: 9)
            Rectangle()
                .fill(isLast ? Color.clear : OpsekColors.border)
                .frame(width: 1.5)
        }
        .padding(.leading, 5)
        .accessibilityHidden(true)
    }

    private var nodeColor: Color {
        snapshot.isRestorable ? OpsekColors.accentMuted : OpsekColors.border
    }

    private func iconButton(
        _ systemName: String,
        help: String,
        tint: Color = OpsekColors.textMuted,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .opsekFont(.iconSmall)
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(Text(help))
    }
}
