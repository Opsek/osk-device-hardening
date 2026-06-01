import SwiftUI
import Domain
import DesignSystem

struct ModuleGroupSection: View {
    let group: ModuleGroup
    let modules: [HardeningModule]
    let isSelected: (String) -> Bool
    let isApplied: (String) -> Bool
    let onToggle: (String) -> Void
    let selectedCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.md) {
            header
            VStack(spacing: 0) {
                ForEach(modules) { module in
                    ModuleRow(
                        module: module,
                        isOn: isSelected(module.id),
                        isApplied: isApplied(module.id),
                        onToggle: { onToggle(module.id) }
                    )
                    if module.id != modules.last?.id {
                        Divider().overlay(OpsekColors.divider)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                    .fill(OpsekColors.surface)
            )
        }
    }

    private var header: some View {
        HStack(spacing: OpsekSpacing.sm) {
            Image(systemName: group.systemImage)
                .foregroundStyle(OpsekColors.accent)
            Text(group.displayName)
                .font(OpsekTypography.titleSmall)
                .foregroundStyle(OpsekColors.textPrimary)
            Spacer()
            Text("\(selectedCount) / \(modules.count) selected")
                .font(OpsekTypography.caption)
                .foregroundStyle(OpsekColors.textMuted)
                .monospacedDigit()
        }
    }
}
