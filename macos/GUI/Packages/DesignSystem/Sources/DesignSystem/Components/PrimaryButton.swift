import SwiftUI

/// Standard CTA button. Used for non-destructive primary actions.
public struct PrimaryButton: View {
    private let title: String
    private let systemImage: String?
    private let action: () -> Void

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
                }
                Text(title)
                    .font(OpsekTypography.labelMedium)
            }
            .foregroundStyle(OpsekColors.textPrimary)
            .padding(.horizontal, OpsekSpacing.lg)
            .padding(.vertical, OpsekSpacing.md)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                    .fill(OpsekColors.surfaceElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                            .stroke(OpsekColors.border, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

#Preview("PrimaryButton") {
    VStack(spacing: OpsekSpacing.md) {
        PrimaryButton("Run audit", systemImage: "checkmark.shield") {}
        PrimaryButton("Open snapshots") {}
    }
    .padding(OpsekSpacing.xl)
    .background(OpsekColors.background)
}
