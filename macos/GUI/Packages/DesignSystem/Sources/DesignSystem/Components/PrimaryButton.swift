import SwiftUI

/// Button sizes from the design handoff: `sm` is 30pt tall with 12pt
/// horizontal padding, `md` is 38pt with 16pt. Both use the same 13pt
/// semibold label (`.labelMedium`). Fonts scale with the window zoom via
/// `.opsekFont`; heights stay fixed like the rest of the chrome.
public enum OpsekButtonSize: Sendable {
    case sm
    case md

    var height: CGFloat { self == .sm ? 30 : 38 }
    var horizontalPadding: CGFloat { self == .sm ? 12 : 16 }
}

/// The default call-to-action button across the app: "Apply", "Continue",
/// "Run scan", "Generate profile". Handoff pill: capsule shape, brand
/// orange `accent` fill, white label (`textOnAccent`), hover `accentHover`,
/// pressed `accentPressed`, disabled at 45% opacity, 0.15s hover transition.
///
/// Use `DangerButton` for destructive actions (Restore, Purge, Reset) and
/// for the rare "Paranoid Mode" hero CTA.
public struct PrimaryButton: View {
    private let title: String
    private let systemImage: String?
    private let size: OpsekButtonSize
    private let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false
    @State private var isPressed = false

    public init(
        _ title: String,
        systemImage: String? = nil,
        size: OpsekButtonSize = .md,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.size = size
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: OpsekSpacing.sm) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .opsekFont(.iconSmall)
                }
                Text(title)
                    .opsekFont(.labelMedium)
            }
            .foregroundStyle(OpsekColors.textOnAccent)
            .padding(.horizontal, size.horizontalPadding)
            .frame(height: size.height)
            .background(
                Capsule(style: .continuous)
                    .fill(fill)
            )
        }
        .buttonStyle(.plain)
        // No system focus ring: macOS draws its accent border around the
        // first button of a sheet and around clicked buttons, which reads
        // as a stray outline on the pill shape.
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
        if isPressed { return OpsekColors.accentPressed }
        if isHovering { return OpsekColors.accentHover }
        return OpsekColors.accent
    }
}

/// Secondary action: same pill shape, neutral card surface with a 1pt
/// `line28` border, warm `cream` hover. Used for "Cancel", "Skip", "Later"
/// and any non-primary action that sits next to a PrimaryButton.
public struct SecondaryButton: View {
    private let title: String
    private let systemImage: String?
    private let size: OpsekButtonSize
    private let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    public init(
        _ title: String,
        systemImage: String? = nil,
        size: OpsekButtonSize = .md,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.size = size
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: OpsekSpacing.sm) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .opsekFont(.iconSmall)
                }
                Text(title)
                    .opsekFont(.labelMedium)
            }
            .foregroundStyle(OpsekColors.textPrimary)
            .padding(.horizontal, size.horizontalPadding)
            .frame(height: size.height)
            .background(
                Capsule(style: .continuous)
                    .fill(isHovering ? OpsekColors.cream : OpsekColors.surfaceElevated)
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(OpsekColors.line28, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
        .focusable(false)
        .opacity(isEnabled ? 1.0 : 0.45)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
    }
}

/// Ghost action: transparent pill, quiet secondary label, subtle `fill05`
/// wash on hover. For tertiary actions ("Clear", "Done", "Show in Finder")
/// that should not read as buttons until hovered.
public struct GhostButton: View {
    private let title: String
    private let systemImage: String?
    private let size: OpsekButtonSize
    private let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    public init(
        _ title: String,
        systemImage: String? = nil,
        size: OpsekButtonSize = .md,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.size = size
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: OpsekSpacing.sm) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .opsekFont(.iconSmall)
                }
                Text(title)
                    .opsekFont(.labelMedium)
            }
            .foregroundStyle(isHovering ? OpsekColors.textPrimary : OpsekColors.textSecondary)
            .padding(.horizontal, size.horizontalPadding)
            .frame(height: size.height)
            .background(
                Capsule(style: .continuous)
                    .fill(isHovering ? OpsekColors.fill05 : Color.clear)
            )
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .focusable(false)
        .opacity(isEnabled ? 1.0 : 0.45)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
    }
}

// MARK: - Press tracking

struct PressEventsModifier: ViewModifier {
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

extension View {
    func pressEvents(onPress: @escaping () -> Void, onRelease: @escaping () -> Void) -> some View {
        modifier(PressEventsModifier(onPress: onPress, onRelease: onRelease))
    }
}

#if canImport(PreviewsMacros)
#Preview("Buttons") {
    VStack(spacing: OpsekSpacing.md) {
        PrimaryButton("Apply protections", systemImage: "checkmark.shield") {}
        PrimaryButton("Run security scan") {}
        SecondaryButton("Skip for now") {}
        GhostButton("Clear") {}
        HStack {
            SecondaryButton("Cancel", size: .sm) {}
            PrimaryButton("Continue", size: .sm) {}
        }
        PrimaryButton("Disabled") {}.disabled(true)
    }
    .padding(OpsekSpacing.xl)
    .background(OpsekColors.background)
}
#endif
