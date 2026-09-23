import SwiftUI
import DesignSystem
import Localization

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
            Text(String(localized: L.Snapshots.Info.title))
                .opsekFont(.titleMedium)
                .tracking(-0.25)
                .foregroundStyle(OpsekColors.textPrimary)
                .accessibilityAddTraits(.isHeader)

            (Text(String(localized: L.Snapshots.Info.body1))
                + emphasis(String(localized: L.Snapshots.Info.body2))
                + Text(String(localized: L.Snapshots.Info.body3))
                + emphasis(String(localized: L.Snapshots.Info.body4))
                + Text(String(localized: L.Snapshots.Info.body5))
                + emphasis(String(localized: L.Snapshots.Info.body6))
                + Text(String(localized: L.Snapshots.Info.body7)))
                .opsekFont(.bodyMedium)
                .lineSpacing(5)
                .foregroundStyle(OpsekColors.t65)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 9) {
                bullet(Text(String(localized: L.Snapshots.Info.bullet1a)) + emphasis(String(localized: L.Snapshots.Info.bullet1b)) + Text(String(localized: L.Snapshots.Info.bullet1c)))
                bullet(emphasis(String(localized: L.Snapshots.Info.bullet2a)) + Text(String(localized: L.Snapshots.Info.bullet2b)) + emphasis(String(localized: L.Snapshots.Info.bullet2c)) + Text(String(localized: L.Snapshots.Info.bullet2d)))
                bullet(emphasis(String(localized: L.Snapshots.Info.bullet3a)) + Text(String(localized: L.Snapshots.Info.bullet3b)))
                // The handoff keeps this one <strong> uncolored: bold, but t65.
                bullet(Text(String(localized: L.Snapshots.Info.bullet4a)).bold() + Text(String(localized: L.Snapshots.Info.bullet4b)))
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
                .accessibilityLabel(Text(String(localized: L.Snapshots.Info.folderA11y)))

            HStack {
                Spacer()
                PrimaryButton(String(localized: L.Snapshots.Info.done), action: onDone)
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
