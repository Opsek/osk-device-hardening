import SwiftUI
import Domain
import DesignSystem

public struct SnapshotsView: View {
    @StateObject private var viewModel: SnapshotsViewModel
    @State private var pendingRestore: Snapshot?

    public init(viewModel: SnapshotsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OpsekSpacing.xl) {
                header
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
        .task {
            if viewModel.snapshots.isEmpty {
                await viewModel.refresh()
            }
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
                    Task { await viewModel.purgeOldSnapshots() }
                } label: {
                    Label("Purge old", systemImage: "trash")
                        .font(OpsekTypography.labelMedium)
                }
                .buttonStyle(.plain)
                .foregroundStyle(OpsekColors.accent)
                .padding(.horizontal, OpsekSpacing.md)
                .padding(.vertical, OpsekSpacing.sm)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                        .fill(OpsekColors.accent.opacity(0.10))
                )
                .disabled(viewModel.isPurging || viewModel.snapshots.isEmpty)
                .help("Removes snapshots older than \(viewModel.settings.snapshotRetentionDays) days. Set the retention in Settings > Logs & Backups (future).")
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: OpsekSpacing.md) {
            Image(systemName: "tray")
                .font(.system(size: 36))
                .foregroundStyle(OpsekColors.textMuted)
            Text("No snapshots yet")
                .font(OpsekTypography.titleSmall)
                .foregroundStyle(OpsekColors.textPrimary)
            Text("Snapshots are created automatically when you apply hardening without skipping the backup modal.")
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
            ScrollView {
                Text(viewModel.restoreLog.isEmpty ? "Waiting for output…" : viewModel.restoreLog)
                    .font(OpsekTypography.mono)
                    .foregroundStyle(OpsekColors.textSecondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(OpsekSpacing.md)
            }
            .frame(maxHeight: 240)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                    .fill(OpsekColors.background)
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
