import SwiftUI
import DesignSystem

/// Type-to-confirm sheet for Paranoid Mode. The "Apply" button stays
/// disabled until the user types `PARANOID` exactly. same friction as
/// GitHub's destructive action confirmations.
public struct ParanoidConfirmationSheet: View {
    @State private var typed: String = ""
    let onCancel: () -> Void
    let onConfirm: () -> Void

    private let requiredPhrase = "PARANOID"

    public init(onCancel: @escaping () -> Void, onConfirm: @escaping () -> Void) {
        self.onCancel = onCancel
        self.onConfirm = onConfirm
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            HStack(spacing: OpsekSpacing.md) {
                Image(systemName: "exclamationmark.shield.fill")
                    .font(.title2)
                    .foregroundStyle(OpsekColors.accent)
                Text("Apply Paranoid Mode")
                    .font(OpsekTypography.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
            }

            Text("Paranoid Mode applies the most aggressive hardening profile. It can break apps, workflows, AirDrop and Bluetooth. A snapshot lets you roll back, but the change is wide.")
                .font(OpsekTypography.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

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
                    Text("Apply Paranoid Mode")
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
                .accessibilityLabel(Text("Apply Paranoid Mode"))
                .accessibilityHint(Text("Applies the most aggressive hardening profile. This may break apps and workflows. A snapshot is taken first so you can roll back."))
            }
        }
        .padding(OpsekSpacing.xl)
        .frame(minWidth: 460)
        .background(OpsekColors.surface)
    }
}

#Preview {
    ParanoidConfirmationSheet(onCancel: {}, onConfirm: {})
}
