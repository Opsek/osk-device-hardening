import SwiftUI

public enum OpsekButtonSize: Sendable {
    case sm, md

    public var height: CGFloat { self == .sm ? 32 : 38 }
    var horizontalPadding: CGFloat { self == .sm ? 13 : 16 }
    public var radius: CGFloat { self == .sm ? 8 : 9 }
}

/// One set of metrics for button labels, hit regions and keyboard focus.
public struct OpsekButtonStyle: ButtonStyle {
    public enum Kind { case primary, secondary, ghost, destructive, external, subtle, tinted, destructiveOutline }

    private let kind: Kind
    private let size: OpsekButtonSize
    @Environment(\.opsekUIScale) private var scale
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false

    public init(_ kind: Kind, size: OpsekButtonSize = .md) {
        self.kind = kind
        self.size = size
    }

    public func makeBody(configuration: Configuration) -> some View {
        let pressed = isEnabled && configuration.isPressed
        let highlighted = isEnabled && hovering
        let shape = RoundedRectangle(cornerRadius: size.radius * scale, style: .continuous)
        return configuration.label
            .opsekFont(kind == .subtle ? .bodyEmphasis : .labelMedium)
            .foregroundStyle(foreground)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, size.horizontalPadding * scale)
            .padding(.vertical, 5 * scale)
            .frame(minHeight: size.height * scale)
            .background(fill(pressed: pressed, highlighted: highlighted), in: shape)
            .overlay {
                if let border = outline(pressed: pressed, highlighted: highlighted) {
                    shape.strokeBorder(border)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(shape)
            .opacity(isEnabled ? 1 : 0.48)
            .onHover { hovering = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: highlighted)
    }

    private var foreground: Color {
        switch kind {
        case .primary: OpsekColors.textOnAccent
        case .destructive: OpsekColors.textOnDanger
        case .external: OpsekColors.textOnChrome
        case .destructiveOutline: OpsekColors.danger
        case .secondary, .ghost, .subtle, .tinted: OpsekColors.textPrimary
        }
    }

    private func outline(pressed: Bool, highlighted: Bool) -> Color? {
        switch kind {
        case .tinted: highlighted || pressed ? OpsekColors.toolbarEdge : OpsekColors.toolbarOutline
        case .external: OpsekColors.textOnChromeMuted.opacity(0.55)
        case .secondary: OpsekColors.line28
        case .destructiveOutline: highlighted || pressed ? OpsekColors.danger : OpsekColors.border
        default: nil
        }
    }

    private func fill(pressed: Bool, highlighted: Bool) -> Color {
        switch kind {
        case .tinted:
            highlighted || pressed ? OpsekColors.accent.opacity(pressed ? 0.22 : 0.16) : OpsekColors.toolbarWash
        case .destructiveOutline:
            OpsekColors.danger.opacity(pressed ? 0.12 : (highlighted ? 0.07 : 0))
        case .primary:
            pressed ? OpsekColors.accentPressed : (highlighted ? OpsekColors.accentHover : OpsekColors.accent)
        case .destructive:
            pressed ? OpsekColors.dangerButtonPressed : (highlighted ? OpsekColors.dangerButtonHover : OpsekColors.dangerButtonBg)
        case .external:
            OpsekColors.textOnChrome.opacity(pressed ? 0.18 : (highlighted ? 0.12 : 0.05))
        case .secondary:
            pressed ? OpsekColors.line18 : (highlighted ? OpsekColors.fill09 : OpsekColors.surfaceElevated)
        case .ghost:
            pressed ? OpsekColors.line18 : (highlighted ? OpsekColors.fill09 : Color.clear)
        case .subtle:
            pressed ? OpsekColors.subtlePressed : (highlighted ? OpsekColors.line12 : OpsekColors.fill09)
        }
    }
}

/// A text button with an optional icon. The style supplies every visual difference.
public struct OpsekButton: View {
    private let kind: OpsekButtonStyle.Kind
    private let title: String
    private let systemImage: String?
    private let size: OpsekButtonSize
    private let action: () -> Void
    @Environment(\.opsekUIScale) private var scale

    public init(
        _ kind: OpsekButtonStyle.Kind,
        _ title: String,
        systemImage: String? = nil,
        size: OpsekButtonSize = .md,
        action: @escaping () -> Void
    ) {
        self.kind = kind
        self.title = title
        self.systemImage = systemImage
        self.size = size
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: OpsekSpacing.sm * scale) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .opsekFont(kind == .tinted ? .iconMedium : .iconSmall)
                        .foregroundStyle(kind == .tinted ? AnyShapeStyle(OpsekColors.warning) : AnyShapeStyle(.foreground))
                        .accessibilityHidden(true)
                }
                Text(title)
            }
        }
        .buttonStyle(OpsekButtonStyle(kind, size: size))
    }
}

#if canImport(PreviewsMacros)
#Preview("Buttons") {
    VStack(spacing: OpsekSpacing.md) {
        OpsekButton(.primary, "Apply protections", systemImage: "checkmark.shield") {}
        OpsekButton(.secondary, "Skip for now") {}
        OpsekButton(.ghost, "Clear") {}
        OpsekButton(.tinted, "Review 5 fixes", systemImage: "checklist", size: .sm) {}
        OpsekButton(.primary, "Disabled") {}.disabled(true)
    }
    .padding(OpsekSpacing.xl)
    .background(OpsekColors.background)
}
#endif
