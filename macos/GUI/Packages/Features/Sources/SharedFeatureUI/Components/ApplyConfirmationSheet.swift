import SwiftUI
import Domain
import DesignSystem

/// Pre-apply modal: "Create a snapshot before applying?" with three actions
/// (Skip / Cancel / Create) and a "Don't ask again" checkbox. Shared by the
/// Dashboard and Modules features, which differ only in the title.
public struct ApplyConfirmationSheet: View {
    public struct Context: Equatable {
        public let title: String
        public let plannedSnapshotPath: URL
        public init(title: String, plannedSnapshotPath: URL) {
            self.title = title
            self.plannedSnapshotPath = plannedSnapshotPath
        }
    }

    public let context: Context
    public let onChoice: (_ behavior: BackupBehavior, _ dontAskAgain: Bool) -> Void
    public let onCancel: () -> Void

    @State private var dontAskAgain = false

    public init(
        context: Context,
        onChoice: @escaping (_ behavior: BackupBehavior, _ dontAskAgain: Bool) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.context = context
        self.onChoice = onChoice
        self.onCancel = onCancel
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            HStack(spacing: OpsekSpacing.md) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.title2)
                    .foregroundStyle(OpsekColors.accent)
                    .accessibilityHidden(true)
                Text(context.title)
                    .opsekFont(.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
            }

            Text("Create a snapshot before applying? A snapshot lets you roll back to the current state from the Snapshots view if something breaks.")
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                Text("Snapshot would be created at:")
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.textMuted)
                Text(context.plannedSnapshotPath.path)
                    .opsekFont(.mono)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .padding(OpsekSpacing.sm)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                            .fill(OpsekColors.surfaceElevated)
                    )
                    .accessibilityLabel(Text("Snapshot path"))
            }

            Button(action: { dontAskAgain.toggle() }) {
                HStack(spacing: OpsekSpacing.sm) {
                    Image(systemName: dontAskAgain ? "checkmark.square.fill" : "square")
                        .font(.title3)
                        .foregroundStyle(dontAskAgain ? OpsekColors.accent : OpsekColors.textMuted)
                    Text("Don't ask again")
                        .opsekFont(.bodyMedium)
                        .foregroundStyle(OpsekColors.textSecondary)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Don't ask again"))
            .accessibilityValue(Text(dontAskAgain ? "Checked" : "Unchecked"))

            HStack {
                SecondaryButton("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                SecondaryButton("Skip snapshot") {
                    onChoice(.skipSnapshot, dontAskAgain)
                }
                PrimaryButton("Create snapshot") {
                    onChoice(.createSnapshot, dontAskAgain)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(OpsekSpacing.xl)
        .frame(minWidth: 500, maxWidth: 640)
        .background(OpsekColors.surface)
    }
}

#if canImport(PreviewsMacros)
#Preview {
    ApplyConfirmationSheet(
        context: .init(
            title: "Apply Recommended",
            plannedSnapshotPath: URL(fileURLWithPath: "/var/backups/macos_hardening/backup_20260524_103045")
        ),
        onChoice: { _, _ in },
        onCancel: {}
    )
}
#endif
