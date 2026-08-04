import SwiftUI
import DesignSystem

/// The prototype's danger gate in front of Strict Mode: the user must type
/// STRICT before the red confirm button unlocks. Shown for the Strict
/// preset and for any custom set that covers all modules.
struct StrictGateSheet: View {
    let moduleCount: Int
    let onCancel: () -> Void
    let onConfirm: () -> Void

    @State private var phrase = ""
    @Environment(\.opsekUIScale) private var uiScale

    private var isUnlocked: Bool {
        phrase.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "STRICT"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            HStack(spacing: OpsekSpacing.md) {
                Image(systemName: "exclamationmark.shield")
                    .font(.title2)
                    .foregroundStyle(OpsekColors.danger)
                    .accessibilityHidden(true)
                Text("Apply Strict Mode")
                    .opsekFont(.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
            }

            Text("Strict Mode applies all \(moduleCount) modules. It turns off AirDrop, Bluetooth and Wi-Fi. Some workflows will stop.")
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                (Text("Type ") + Text("STRICT").bold() + Text(" to confirm:"))
                    .opsekFont(.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
                TextField("STRICT", text: $phrase)
                    .textFieldStyle(.plain)
                    .opsekFont(.mono)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .padding(OpsekSpacing.sm)
                    .background(
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                            .fill(OpsekColors.surfaceElevated)
                            .overlay(
                                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                                    .stroke(isUnlocked ? OpsekColors.accent : OpsekColors.border, lineWidth: 1)
                            )
                    )
                    .accessibilityLabel(Text("Type STRICT to confirm"))
            }

            HStack {
                Button("Cancel", action: onCancel)
                    .buttonStyle(.plain)
                    .opsekFont(.labelMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(action: onConfirm) {
                    Text("Apply Strict Mode")
                        .opsekFont(.labelMedium)
                        .foregroundStyle(OpsekColors.textOnAccent)
                        .padding(.horizontal, OpsekSpacing.lg)
                        .padding(.vertical, OpsekSpacing.sm)
                        .background(Capsule().fill(OpsekColors.danger))
                        .opacity(isUnlocked ? 1 : 0.5)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!isUnlocked)
                .keyboardShortcut(.defaultAction)
                .accessibilityHint(Text(isUnlocked ? "" : "Type STRICT first"))
            }
        }
        .padding(OpsekSpacing.xl)
        .frame(width: 540 * uiScale)
    }
}

#if canImport(PreviewsMacros)
#Preview {
    StrictGateSheet(moduleCount: 59, onCancel: {}, onConfirm: {})
}
#endif
