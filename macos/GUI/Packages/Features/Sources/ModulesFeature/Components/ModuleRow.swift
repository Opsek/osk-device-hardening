import SwiftUI
import Domain
import DesignSystem

struct ModuleRow: View {
    let module: HardeningModule
    let isOn: Bool
    let isApplied: Bool
    let onToggle: () -> Void

    var body: some View {
        let isSelected = isOn || isApplied
        Button(action: onToggle) {
            HStack(alignment: .top, spacing: OpsekSpacing.md) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? OpsekColors.accent : OpsekColors.textMuted)
                VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                    HStack(spacing: OpsekSpacing.sm) {
                        Text(module.displayName)
                            .opsekFont(.labelMedium)
                            .foregroundStyle(isApplied ? OpsekColors.textSecondary : OpsekColors.textPrimary)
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
                        .opsekFont(.caption)
                        .foregroundStyle(OpsekColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            .padding(OpsekSpacing.md)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                    .fill(isSelected && !isApplied ? OpsekColors.accent.opacity(0.06) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isApplied)
        .accessibilityLabel(Text(module.displayName))
        .accessibilityValue(Text(isApplied ? "Applied" : (isOn ? "Selected" : "Not selected")))
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }

    private func badge(text: String, color: Color) -> some View {
        Text(text)
            .opsekFont(.labelSmall)
            .foregroundStyle(color)
            .padding(.horizontal, OpsekSpacing.sm)
            .padding(.vertical, OpsekSpacing.xxs)
            .background(
                Capsule().fill(color.opacity(0.12))
            )
    }
}
