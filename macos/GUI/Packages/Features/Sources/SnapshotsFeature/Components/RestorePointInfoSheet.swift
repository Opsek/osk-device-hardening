import SwiftUI
import DesignSystem

/// Explains what a restore point is and is not. Opened from the "?" button
/// on the stats strip; pure information, so the only action is Done.
/// Mirrors the handoff's mInfo: 540pt wide, 17/800 title, 12.5 body at 1.6
/// line-height in t65 with bold ink <strong> runs, accent "·" bullets, the
/// backup root in a mono box on the field fill.
struct RestorePointInfoSheet: View {
    @Environment(\.opsekUIScale) private var uiScale
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What is a restore point?")
                .opsekFont(.titleMedium)
                .tracking(-0.25)
                .foregroundStyle(OpsekColors.textPrimary)
                .accessibilityAddTraits(.isHeader)

            (Text("A copy of every setting the hardening modules touch: defaults domains, service states and firewall rules, plus a ")
                + emphasis("rollback script")
                + Text(" that writes them all back. It covers ")
                + emphasis("device settings only")
                + Text(". Your files, apps and personal data are ")
                + emphasis("never included or modified")
                + Text("."))
                .opsekFont(.bodyMedium)
                .lineSpacing(5)
                .foregroundStyle(OpsekColors.t65)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 9) {
                bullet(Text("One is saved ") + emphasis("automatically before every Apply") + Text(". Create saves one on demand."))
                bullet(emphasis("Restore") + Text(" runs the rollback script: every captured setting is written back and ") + emphasis("anything applied after that point is reverted") + Text("."))
                bullet(emphasis("Deleting a point never changes your Mac.") + Text(" You only lose the ability to roll back to it."))
                // The handoff keeps this one <strong> uncolored: bold, but t65.
                bullet(Text("No rollback").bold() + Text(" marks a point whose rollback script is missing or incomplete, usually an interrupted backup. Its files stay on disk for manual inspection, but one-click restore is disabled."))
            }

            Text("/var/backups/macos_hardening/")
                .opsekFont(.mono)
                .foregroundStyle(OpsekColors.textPrimary)
                .textSelection(.enabled)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.row, style: .continuous)
                        .fill(OpsekColors.field)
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

    /// Bold ink run inside the t65 body, the handoff's <strong>.
    private func emphasis(_ text: String) -> Text {
        Text(text).bold().foregroundColor(OpsekColors.textPrimary)
    }

    private func bullet(_ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Text("·")
                .bold()
                .foregroundStyle(OpsekColors.accent)
                .accessibilityHidden(true)
            text
                .lineSpacing(4.5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .opsekFont(.bodyMedium)
        .foregroundStyle(OpsekColors.t65)
    }
}
