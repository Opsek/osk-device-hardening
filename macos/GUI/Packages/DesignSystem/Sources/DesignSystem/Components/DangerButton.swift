import SwiftUI

/// High-emphasis destructive action button. Reserved for the rare cases
/// where the user is about to do something genuinely irreversible:
/// "Paranoid Mode" with non-trivial breakage risk, "Restore previous
/// state" (overwrites the live system), "Delete all snapshots".
///
/// Visually distinct from `PrimaryButton` (which is slate-blue) so that
/// "this is the dangerous one" reads instantly. No pulse, no glow, no
/// scale-on-hover — those alarm signals were removed when the brief
/// pivoted to a calm clinical tone. A subtle hover darken is enough;
/// the colour itself is the warning.
public struct DangerButton: View {
    private let title: String
    private let subtitle: String?
    private let systemImage: String?
    private let action: () -> Void

    @State private var isHovering = false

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
                            .font(.system(size: 16, weight: .medium))
                    }
                    Text(title)
                        .font(OpsekTypography.titleSmall)
                }
                if let subtitle {
                    Text(subtitle)
                        .font(OpsekTypography.caption)
                        .opacity(0.9)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, OpsekSpacing.xl)
            .padding(.vertical, OpsekSpacing.lg)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                    .fill(isHovering ? OpsekColors.accentMuted : OpsekColors.accent)
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
    }
}

#Preview("DangerButton") {
    VStack(spacing: OpsekSpacing.md) {
        DangerButton(
            "Paranoid Mode",
            subtitle: "Maximum hardening — may break workflows",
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
