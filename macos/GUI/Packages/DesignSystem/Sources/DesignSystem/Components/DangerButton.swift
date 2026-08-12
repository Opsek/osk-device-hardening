import SwiftUI

/// High-emphasis destructive action button. Reserved for the rare cases
/// where the user is about to do something genuinely irreversible:
/// "Paranoid Mode" with non-trivial breakage risk, "Restore previous
/// state" (overwrites the live system), "Delete all snapshots".
///
/// Visually distinct from `PrimaryButton` (which is brand orange): this one
/// carries the handoff's reserved danger red (`dangerButtonBg`, hover
/// `dangerButtonHover`, pressed `dangerButtonPressed`) so "this is the
/// dangerous one" reads instantly. No pulse, glow, or scale-on-hover; the
/// colour itself is the warning. White label per the handoff.
public struct DangerButton: View {
    private let title: String
    private let subtitle: String?
    private let systemImage: String?
    private let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false
    @State private var isPressed = false

    public init(
        _ title: String,
        subtitle: String? = nil,
        systemImage: String? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            VStack(spacing: OpsekSpacing.xs) {
                HStack(spacing: OpsekSpacing.sm) {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .opsekFont(.iconMedium)
                    }
                    Text(title)
                        .opsekFont(.titleSmall)
                }
                if let subtitle {
                    Text(subtitle)
                        .opsekFont(.caption)
                        .opacity(0.9)
                }
            }
            .foregroundStyle(OpsekColors.textOnDanger)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, OpsekSpacing.xl)
            .padding(.vertical, OpsekSpacing.lg)
            .background(
                Capsule(style: .continuous)
                    .fill(fill)
            )
        }
        .buttonStyle(.plain)
        .focusable(false)
        .opacity(isEnabled ? 1.0 : 0.45)
        .onHover { isHovering = $0 }
        .pressEvents(
            onPress: { isPressed = true },
            onRelease: { isPressed = false }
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
#Preview("DangerButton") {
    VStack(spacing: OpsekSpacing.md) {
        DangerButton(
            "Paranoid Mode",
            subtitle: "Maximum hardening. May break workflows.",
            systemImage: "exclamationmark.shield"
        ) {}
        DangerButton(
            "Restore previous state",
            systemImage: "arrow.uturn.backward"
        ) {}
    }
    .padding(OpsekSpacing.xxl)
    .frame(width: 480)
    .background(OpsekColors.background)
}
#endif
