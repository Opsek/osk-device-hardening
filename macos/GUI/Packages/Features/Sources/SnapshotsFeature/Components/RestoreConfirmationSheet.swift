import SwiftUI
import Domain
import DesignSystem

/// Type-to-confirm sheet for snapshot restoration. Restore overwrites the
/// current system state with the snapshot's contents, so we apply the same
/// friction as Paranoid Mode: the Restore button stays disabled until the
/// user types `RESTORE` exactly.
public struct RestoreConfirmationSheet: View {
    @State private var typed: String = ""
    public let snapshot: Snapshot
    public let onCancel: () -> Void
    public let onConfirm: () -> Void

    private let requiredPhrase = "RESTORE"

    public init(snapshot: Snapshot, onCancel: @escaping () -> Void, onConfirm: @escaping () -> Void) {
        self.snapshot = snapshot
        self.onCancel = onCancel
        self.onConfirm = onConfirm
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            HStack(spacing: OpsekSpacing.md) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.title2)
                    .foregroundStyle(OpsekColors.accent)
                Text("Restore snapshot")
                    .font(OpsekTypography.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
            }
            Text("This will run the rollback script for the snapshot below, overwriting any configuration changes made since it was created.")
                .font(OpsekTypography.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                detailRow(label: "Captured", value: formattedDate)
                detailRow(label: "Source", value: snapshot.id.path)
                detailRow(label: "Files", value: "\(snapshot.fileCount)")
            }
            .padding(OpsekSpacing.md)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                    .fill(OpsekColors.surfaceElevated)
            )

            VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
                (Text("Type ") + Text(requiredPhrase).fontWeight(.semibold) + Text(" to confirm:"))
                    .font(OpsekTypography.bodyMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                TextField(requiredPhrase, text: $typed)
                    .textFieldStyle(.roundedBorder)
                    .font(OpsekTypography.mono)
                    .autocorrectionDisabled(true)
                    .accessibilityLabel(Text("Confirmation phrase"))
                    .accessibilityHint(Text("Type \(requiredPhrase) in capital letters to enable the button"))
            }

            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                    .foregroundStyle(OpsekColors.textSecondary)
                let isReady = typed == requiredPhrase
                Button(action: onConfirm) {
                    Text("Restore now")
                        .font(OpsekTypography.labelMedium)
                        .foregroundStyle(OpsekColors.textOnDanger)
                        .padding(.horizontal, OpsekSpacing.lg)
                        .padding(.vertical, OpsekSpacing.md)
                        .background(
                            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                                .fill(isReady ? OpsekColors.danger : OpsekColors.danger.opacity(0.35))
                        )
                }
                .buttonStyle(.plain)
                .disabled(!isReady)
                .accessibilityLabel(Text("Restore now"))
                .accessibilityHint(Text("Runs the rollback script and overwrites configuration changes made since this snapshot was captured."))
            }
        }
        .padding(OpsekSpacing.xl)
        .frame(minWidth: 480)
        .background(OpsekColors.surface)
    }

    private var formattedDate: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: snapshot.timestamp)
    }

    private func detailRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(OpsekTypography.caption)
                .foregroundStyle(OpsekColors.textMuted)
                .frame(width: 80, alignment: .leading)
            Text(value)
                .font(OpsekTypography.mono)
                .foregroundStyle(OpsekColors.textPrimary)
                .textSelection(.enabled)
            Spacer()
        }
    }
}
