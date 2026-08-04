import SwiftUI
import DesignSystem

/// Explains what a restore point is and is not. Opened from the "?" button
/// on the stats strip; pure information, so the only action is Done.
struct RestorePointInfoSheet: View {
    @Environment(\.opsekUIScale) private var uiScale
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            Text("What is a restore point?")
                .opsekFont(.titleMedium)
                .foregroundStyle(OpsekColors.textPrimary)
                .accessibilityAddTraits(.isHeader)

            Text("A copy of every setting the hardening modules touch: defaults domains, service states and firewall rules, plus a rollback script that writes them all back. It covers device settings only. Your files, apps and personal data are never included or modified.")
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: OpsekSpacing.md) {
                bullet("One is saved automatically before every Apply. Create saves one on demand.")
                bullet("Restore runs the rollback script: every captured setting is written back and anything applied after that point is reverted.")
                bullet("Deleting a point never changes your Mac. You only lose the ability to roll back to it.")
                bullet("No rollback marks a point whose rollback script is missing or incomplete, usually an interrupted backup. Its files stay on disk for manual inspection, but one-click restore is disabled.")
            }

            Text("/var/backups/macos_hardening/")
                .opsekFont(.mono)
                .foregroundStyle(OpsekColors.textPrimary)
                .textSelection(.enabled)
                .padding(OpsekSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                        .fill(OpsekColors.surfaceElevated)
                )
                .accessibilityLabel(Text("Restore points folder: /var/backups/macos_hardening/"))

            HStack {
                Spacer()
                PrimaryButton("Done", action: onDone)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(OpsekSpacing.xl)
        .frame(width: 540 * uiScale)
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.sm) {
            Text("·")
                .opsekFont(.bodyEmphasis)
                .foregroundStyle(OpsekColors.accent)
                .accessibilityHidden(true)
            Text(text)
                .opsekFont(.caption)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
