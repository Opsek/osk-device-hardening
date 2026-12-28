import SwiftUI
import Domain
import DesignSystem
import Localization
import SharedFeatureUI

struct ModuleGroupSection: View {
    let group: ModuleGroup
    let modules: [HardeningModule]
    let isSelected: (String) -> Bool
    let isApplied: (String) -> Bool
    let onToggle: (String) -> Void
    let selectedCount: Int

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(OpsekColors.divider).frame(height: 1)
            VStack(spacing: OpsekSpacing.xxs) {
                ForEach(modules) { module in
                    if module.id != modules.first?.id {
                        Rectangle().fill(OpsekColors.divider).frame(height: 1)
                            .padding(.horizontal, OpsekSpacing.md)
                    }
                    ModuleRow(
                        module: module,
                        isOn: isSelected(module.id),
                        isApplied: isApplied(module.id),
                        onToggle: { onToggle(module.id) }
                    )
                }
            }
            .padding(OpsekSpacing.sm)
        }
        .opsekPanel()
    }

    private var header: some View {
        HStack(spacing: 9) {
            Image(systemName: group.systemImage)
                .opsekFont(.iconMedium)
                .foregroundStyle(OpsekColors.textSecondary)
                .accessibilityHidden(true)
            Text(group.title)
                .opsekFont(.labelMedium)
                .foregroundStyle(OpsekColors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Text(L.Modules.groupSelected(selected: selectedCount, total: modules.count))
                .opsekFont(.bodyEmphasis)
                .foregroundStyle(OpsekColors.textSecondary)
                .monospacedDigit()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, OpsekSpacing.md)
        .background(OpsekColors.card2)
    }
}
