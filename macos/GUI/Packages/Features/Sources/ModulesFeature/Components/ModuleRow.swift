import SwiftUI
import Domain
import DesignSystem

struct ModuleRow: View {
    let module: HardeningModule
    let isOn: Bool
    let isApplied: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(alignment: .top, spacing: OpsekSpacing.md) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isOn ? OpsekColors.accent : OpsekColors.textMuted)
                VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                    HStack(spacing: OpsekSpacing.sm) {
                        Text(module.displayName)
                            .font(OpsekTypography.labelMedium)
                            .foregroundStyle(OpsekColors.textPrimary)
                        if module.inRecommended {
                            badge(text: "Recommended", color: OpsekColors.success)
                        }
                        if module.inParanoid && !module.inRecommended {
                            badge(text: "Paranoid only", color: OpsekColors.accent)
                        }
                        if isApplied {
                            badge(text: "Applied", color: OpsekColors.success)
                        }
                    }
                    Text(module.summary)
                        .font(OpsekTypography.caption)
                        .foregroundStyle(OpsekColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            .padding(OpsekSpacing.md)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                    .fill(isOn ? OpsekColors.accent.opacity(0.06) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(module.displayName))
        .accessibilityValue(Text(isApplied ? (isOn ? "Selected, applied" : "Not selected, applied") : (isOn ? "Selected" : "Not selected")))
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }

    private func badge(text: String, color: Color) -> some View {
        Text(text)
            .font(OpsekTypography.labelSmall)
            .foregroundStyle(color)
            .padding(.horizontal, OpsekSpacing.sm)
            .padding(.vertical, OpsekSpacing.xxs)
            .background(
                Capsule().fill(color.opacity(0.12))
            )
    }
}
