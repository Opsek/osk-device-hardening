import SwiftUI
import Domain
import DesignSystem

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
            .padding(OpsekSpacing.sm)
        }
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous))
    }

    private var header: some View {
        HStack(spacing: OpsekSpacing.sm) {
            Image(systemName: group.systemImage)
                .opsekFont(.iconSmall)
                .foregroundStyle(OpsekColors.textMuted)
                .accessibilityHidden(true)
            Text(group.displayName)
                .kicker()
                .foregroundStyle(OpsekColors.textMuted)
            Spacer()
            Text("\(selectedCount) / \(modules.count) selected")
                .opsekFont(.monoSmall)
                .foregroundStyle(OpsekColors.textMuted)
                .monospacedDigit()
        }
        .padding(.horizontal, OpsekSpacing.lg)
        .padding(.vertical, OpsekSpacing.md)
        .background(OpsekColors.surface)
    }
}
