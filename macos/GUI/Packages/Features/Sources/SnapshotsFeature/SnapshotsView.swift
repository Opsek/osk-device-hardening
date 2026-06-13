import SwiftUI
import Domain
import DesignSystem
import SharedFeatureUI

public struct SnapshotsView: View {
    @StateObject private var viewModel: SnapshotsViewModel
    @State private var pendingRestore: Snapshot?
    @State private var showingPurgeConfirm = false

    public init(viewModel: SnapshotsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OpsekSpacing.xl) {
                header
                autoSnapshotExplainer
                if viewModel.snapshots.isEmpty {
                    emptyState
                } else {
                    snapshotList
                }
                if viewModel.isRestoring || !viewModel.restoreLog.isEmpty {
                    restoreLogSection
                }
                if let msg = viewModel.purgeMessage {
                    Text(msg)
                        .font(OpsekTypography.caption)
                        .foregroundStyle(OpsekColors.textSecondary)
                        .padding(OpsekSpacing.sm)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                                .fill(OpsekColors.surface)
                        )
                }
            }
            .padding(OpsekSpacing.xl)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OpsekColors.background)
        .announcesError(viewModel.restoreError)
        .announcesError(viewModel.loadError)
        .task {
            // Refresh on every appearance, not only when empty, so a snapshot
            // created by an Apply on another tab shows up on return and a stale
            // load error clears once permissions are repaired.
            await viewModel.refresh()
        }
        .sheet(item: $pendingRestore) { snapshot in
            RestoreConfirmationSheet(
                snapshot: snapshot,
                onCancel: { pendingRestore = nil },
                onConfirm: {
                    pendingRestore = nil
                    Task { await viewModel.restore(snapshot) }
                }
            )
        }
        .confirmationDialog(
            "Delete old snapshots?",
            isPresented: $showingPurgeConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                Task { await viewModel.purgeOldSnapshots() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently deletes snapshots older than \(viewModel.settings.snapshotRetentionDays) days. This cannot be undone.")
        }
    }

    /// Placeholder line shown while a restore is starting up but before the
    /// first chunk of output arrives, so the log panel is never blank.
    private var displayLog: [LogLine] {
        viewModel.restoreLog.isEmpty
            ? [LogLine(id: 0, text: "Waiting for output…", kind: .plain)]
            : viewModel.restoreLog
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text("Snapshots")
                    .font(OpsekTypography.titleLarge)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text("\(viewModel.snapshots.count) snapshot\(viewModel.snapshots.count == 1 ? "" : "s") at /var/backups/macos_hardening/")
                    .font(OpsekTypography.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
            }
            Spacer()
            HStack(spacing: OpsekSpacing.sm) {
                Button {
                    Task { await viewModel.refresh() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                        .font(OpsekTypography.labelMedium)
                }
                .buttonStyle(.plain)
                .foregroundStyle(OpsekColors.textPrimary)
                .padding(.horizontal, OpsekSpacing.md)
                .padding(.vertical, OpsekSpacing.sm)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                        .fill(OpsekColors.surfaceElevated)
                )
                .disabled(viewModel.isLoading)

                Button {
                    showingPurgeConfirm = true
                } label: {
                    Label("Purge old", systemImage: "trash")
                        .font(OpsekTypography.labelMedium)
                }
                .buttonStyle(.plain)
                .foregroundStyle(OpsekColors.danger)
                .padding(.horizontal, OpsekSpacing.md)
                .padding(.vertical, OpsekSpacing.sm)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                        .fill(OpsekColors.danger.opacity(0.10))
                )
                .disabled(viewModel.isPurging || viewModel.snapshots.isEmpty)
                .help("Removes snapshots older than \(viewModel.settings.snapshotRetentionDays) days (default 30).")
                .accessibilityHint(Text("Permanently deletes snapshots older than \(viewModel.settings.snapshotRetentionDays) days. Asks for confirmation first."))
            }
        }
    }

    /// Explainer banner that sits above the snapshot list. Tells the user
    /// up-front how snapshots come into existence so they don't go looking
    /// for a "Take snapshot now" button that doesn't exist on purpose
    /// (snapshots are always tied to a hardening Apply via macos/main.sh).
    private var autoSnapshotExplainer: some View {
        HStack(alignment: .top, spacing: OpsekSpacing.md) {
            Image(systemName: "info.circle.fill")
                .font(.title3)
                .foregroundStyle(OpsekColors.accent)
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text("How snapshots work")
                    .font(OpsekTypography.labelMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text("A snapshot is taken automatically just before every Apply, unless you skip the backup in the modal. Each snapshot is a copy of the files the hardening is about to change, plus a one-click rollback script. You can restore any snapshot from this view at any time.")
                    .font(OpsekTypography.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(OpsekSpacing.lg)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.accentWash)
        )
    }

    private var emptyState: some View {
        VStack(spacing: OpsekSpacing.md) {
            Image(systemName: "tray")
                .font(.title)
                .foregroundStyle(OpsekColors.textMuted)
            Text("No snapshots yet")
                .font(OpsekTypography.titleSmall)
                .foregroundStyle(OpsekColors.textPrimary)
            Text("Apply a profile from the Dashboard, or pick individual modules from the Modules tab, to create your first snapshot.")
                .font(OpsekTypography.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 480)
            if let err = viewModel.loadError {
                Text(err)
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.danger)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(OpsekSpacing.xxl)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surface)
        )
    }

    private var snapshotList: some View {
        VStack(spacing: OpsekSpacing.sm) {
            ForEach(viewModel.snapshots) { snapshot in
                SnapshotRow(snapshot: snapshot) {
                    pendingRestore = snapshot
                }
                .disabled(viewModel.isRestoring)
            }
        }
    }

    private var restoreLogSection: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            HStack {
                Text("Restore in progress")
                    .font(OpsekTypography.titleSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
                if viewModel.isRestoring {
                    ProgressView().controlSize(.small).padding(.leading, OpsekSpacing.xs)
                }
                Spacer()
            }
            LiveLogView(
                lines: displayLog,
                isStreaming: viewModel.isRestoring,
                maxHeight: 240
            )
            if let error = viewModel.restoreError {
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
}
