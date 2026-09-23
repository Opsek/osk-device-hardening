import SwiftUI
import Domain
import DesignSystem
import Localization

/// The prototype's danger gate in front of Strict Mode: the user must type
/// STRICT before the red confirm button unlocks. Shown for the Strict
/// preset and for any custom set that covers all modules.
struct StrictGateSheet: View {
    let moduleCount: Int
    let onCancel: () -> Void
    let onConfirm: () -> Void

    @State private var phrase = ""
    @FocusState private var phraseFocused: Bool
    @Environment(\.opsekUIScale) private var uiScale

    private var isUnlocked: Bool {
        phrase.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "STRICT"
    }

    /// Display-side uppercase, like the handoff's `text-transform:uppercase`
    /// input: whatever the user types shows and stores as caps. The unlock
    /// check above stays case-insensitive on its own.
    private var uppercasedPhrase: Binding<String> {
        Binding(
            get: { phrase },
            set: { phrase = $0.uppercased() }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 9) {
                Image(systemName: "exclamationmark.shield")
                    .font(.system(size: 21 * uiScale, weight: .medium))
                    .foregroundStyle(OpsekColors.danger)
                    .accessibilityHidden(true)
                Text(String(localized: L.Modules.StrictGate.title))
                    .opsekFont(.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
            }

            Text(L.Modules.StrictGate.body(count: moduleCount))
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.t65)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 7) {
                Text(String(localized: L.Modules.StrictGate.typePrompt))
                    .opsekFont(.bodyMedium)
                    .foregroundStyle(OpsekColors.t65)
                TextField(String(localized: L.Modules.StrictGate.placeholder), text: uppercasedPhrase)
                    .textFieldStyle(.plain)
                    .opsekFont(.mono)
                    .tracking(1.32) // .12em at 11px, per the handoff
                    .foregroundStyle(OpsekColors.textPrimary)
                    .padding(.horizontal, OpsekSpacing.md)
                    .frame(height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.input, style: .continuous)
                            .fill(OpsekColors.surfaceElevated)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.input, style: .continuous)
                            .stroke(phraseFocused ? OpsekColors.accent : OpsekColors.line18, lineWidth: 1)
                    )
                    .overlay(
                        // Handoff focus ring: 3px accent at 16% around the border.
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.input + 1.5, style: .continuous)
                            .stroke(OpsekColors.accent.opacity(0.16), lineWidth: 3)
                            .opacity(phraseFocused ? 1 : 0)
                    )
                    .focused($phraseFocused)
                    .accessibilityLabel(Text(L.Modules.StrictGate.a11yLabel))
            }

            HStack {
                Button(String(localized: L.Common.cancel), action: onCancel)
                    .buttonStyle(.plain)
                    .focusable(false)
                    .opsekFont(.labelMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .keyboardShortcut(.cancelAction)
                Spacer()
                DangerCapsuleButton(
                    title: String(localized: L.Modules.StrictGate.title),
                    isEnabled: isUnlocked,
                    action: onConfirm
                )
                    .keyboardShortcut(.defaultAction)
                    .accessibilityHint(Text(isUnlocked ? "" : String(localized: L.Modules.StrictGate.typeHint)))
            }
        }
        .padding(OpsekSpacing.xl)
        .frame(width: 540 * uiScale)
        .onAppear { phraseFocused = true }
    }
}

/// The handoff's md danger pill: capsule at `dangerButtonBg`, hover
/// `dangerButtonHover`, pressed `dangerButtonPressed`, white label. Sized
/// like `OpsekButtonSize.md` (38pt tall, 16pt horizontal padding).
private struct DangerCapsuleButton: View {
    let title: String
    let isEnabled: Bool
    let action: () -> Void

    @State private var isHovering = false
    @State private var isPressed = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .opsekFont(.labelMedium)
                .foregroundStyle(OpsekColors.textOnDanger)
                .padding(.horizontal, OpsekSpacing.lg)
                .frame(height: 38)
                .background(Capsule(style: .continuous).fill(fill))
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .focusable(false)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1.0 : 0.45)
        .onHover { isHovering = $0 }
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .animation(.easeOut(duration: 0.15), value: isPressed)
    }

    private var fill: Color {
        if isPressed { return OpsekColors.dangerButtonPressed }
        if isHovering { return OpsekColors.dangerButtonHover }
        return OpsekColors.dangerButtonBg
    }
}

#if canImport(PreviewsMacros)
#Preview {
    StrictGateSheet(moduleCount: ModuleCatalog.paranoidSelection.count, onCancel: {}, onConfirm: {})
}
#endif
