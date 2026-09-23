import SwiftUI
import Domain
import DesignSystem
import Localization

/// One category card: kicker header bar with icon and "x / y selected"
/// counter, then the module rows on the card surface.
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
            Divider().overlay(OpsekColors.divider)
            VStack(spacing: 1) {
                ForEach(modules) { module in
                    ModuleRow(
                        module: module,
                        isOn: isSelected(module.id),
                        isApplied: isApplied(module.id),
                        onToggle: { onToggle(module.id) }
                    )
                }
            }
            .padding(7)
        }
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous))
    }

    private var header: some View {
        HStack(spacing: 9) {
            Image(systemName: group.systemImage)
                .opsekFont(.iconMedium)
                .foregroundStyle(OpsekColors.t55)
                .accessibilityHidden(true)
            Text(group.displayName)
                .kicker()
                .foregroundStyle(OpsekColors.t55)
            Spacer()
            Text(L.Modules.groupSelected(selected: selectedCount, total: modules.count))
                .opsekFont(.monoSmall)
                .foregroundStyle(OpsekColors.t55)
                .monospacedDigit()
        }
        .padding(.horizontal, OpsekSpacing.lg)
        .padding(.vertical, 11)
        .background(OpsekColors.card2)
    }
}
