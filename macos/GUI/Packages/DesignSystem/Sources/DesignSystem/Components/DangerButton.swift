import SwiftUI

/// High-emphasis destructive action button. Backs the "Paranoid Mode" /
/// "Under Attack" call to action (Phase 2). The subtle pulsing halo signals
/// gravity without being noisy.
public struct DangerButton: View {
    private let title: String
    private let subtitle: String?
    private let systemImage: String?
    private let action: () -> Void

    @State private var isHovering = false
    @State private var pulse = false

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
                            .font(.title3)
                    }
                    Text(title)
                        .font(OpsekTypography.titleSmall)
                }
                if let subtitle {
                    Text(subtitle)
                        .font(OpsekTypography.caption)
                        .opacity(0.85)
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, OpsekSpacing.xl)
            .padding(.vertical, OpsekSpacing.lg)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                    .fill(OpsekColors.accent)
                    .shadow(
                        color: OpsekColors.accent.opacity(pulse ? 0.5 : 0.25),
                        radius: pulse ? 14 : 8,
                        x: 0,
                        y: 0
                    )
            )
            .scaleEffect(isHovering ? 1.02 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeInOut(duration: 0.18), value: isHovering)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                pulse.toggle()
            }
        }
    }
}

#Preview("DangerButton") {
    DangerButton(
        "Paranoid Mode",
        subtitle: "Maximum hardening — may break workflows",
        systemImage: "exclamationmark.shield.fill"
    ) {}
        .padding(OpsekSpacing.xxl)
        .frame(width: 480)
        .background(OpsekColors.background)
}
