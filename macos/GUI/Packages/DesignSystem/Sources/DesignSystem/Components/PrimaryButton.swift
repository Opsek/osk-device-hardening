import SwiftUI

/// The default call-to-action button across the app: "Apply", "Continue",
/// "Run check", "Generate profile". Carries the affordance weight via the
/// brand orange `actionPrimary`, not OPSEK red. novice users press these
/// buttons constantly, alarming them on every click would undo the calm
/// clinical tone (see `.impeccable.md`). Text uses `textOnAccent` (a deep
/// ink) rather than white so the label clears WCAG AA on the orange fill.
///
/// Use `DangerButton` for destructive actions (Restore, Purge, Reset) and
/// for the rare "Paranoid Mode" hero CTA.
public struct PrimaryButton: View {
    private let title: String
    private let systemImage: String?
    private let action: () -> Void

    @State private var isHovering = false
    @State private var isPressed = false
    @FocusState private var isFocused: Bool

    public init(_ title: String, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: OpsekSpacing.sm) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(OpsekTypography.iconSmall)
                }
                Text(title)
                    .font(OpsekTypography.labelMedium)
            }
            .foregroundStyle(OpsekColors.textOnAccent)
            .padding(.horizontal, OpsekSpacing.lg)
            .padding(.vertical, OpsekSpacing.md)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                    .fill(isHovering ? OpsekColors.actionPrimaryHover : OpsekColors.actionPrimary)
            )
            .focusRing(isFocused, cornerRadius: OpsekSpacing.Radius.small)
            .opacity(isPressed ? 0.92 : 1.0)
        }
        .buttonStyle(.plain)
        .focused($isFocused)
        .onHover { isHovering = $0 }
        .pressEvents(
            onPress: { isPressed = true },
            onRelease: { isPressed = false }
        )
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .animation(.easeOut(duration: 0.12), value: isFocused)
    }
}

/// Secondary action. same shape, neutral surface, used for "Cancel",
/// "Skip", "Later" and any non-primary action that sits next to a
/// PrimaryButton.
public struct SecondaryButton: View {
    private let title: String
    private let systemImage: String?
    private let action: () -> Void

    @State private var isHovering = false
    @FocusState private var isFocused: Bool

    public init(_ title: String, systemImage: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: OpsekSpacing.sm) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(OpsekTypography.iconSmall)
                }
                Text(title)
                    .font(OpsekTypography.labelMedium)
            }
            .foregroundStyle(OpsekColors.textPrimary)
            .padding(.horizontal, OpsekSpacing.lg)
            .padding(.vertical, OpsekSpacing.md)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                    .fill(isHovering ? OpsekColors.surfaceOverlay : OpsekColors.surfaceElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                            .stroke(OpsekColors.border, lineWidth: 1)
                    )
            )
            .focusRing(isFocused, cornerRadius: OpsekSpacing.Radius.small)
        }
        .buttonStyle(.plain)
        .focused($isFocused)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .animation(.easeOut(duration: 0.12), value: isFocused)
    }
}

// MARK: - Press tracking

private struct PressEventsModifier: ViewModifier {
    let onPress: () -> Void
    let onRelease: () -> Void

    func body(content: Content) -> some View {
        content
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in onPress() }
                    .onEnded { _ in onRelease() }
            )
    }
}

private extension View {
    func pressEvents(onPress: @escaping () -> Void, onRelease: @escaping () -> Void) -> some View {
        modifier(PressEventsModifier(onPress: onPress, onRelease: onRelease))
    }
}

#Preview("Primary + Secondary") {
    VStack(spacing: OpsekSpacing.md) {
        PrimaryButton("Apply protections", systemImage: "checkmark.shield") {}
        PrimaryButton("Run security check") {}
        SecondaryButton("Skip for now") {}
        HStack {
            SecondaryButton("Cancel") {}
            PrimaryButton("Continue") {}
        }
    }
    .padding(OpsekSpacing.xl)
    .background(OpsekColors.background)
}
