import SwiftUI
import Domain
import DesignSystem
import Localization

extension HardeningModule {
    var localizedName: String { L.Modules.name(id: id, fallback: displayName) }
    var localizedSummary: String { L.Modules.summary(id: id, fallback: summary) }
}

struct ModuleRow: View {
    let module: HardeningModule
    let isOn: Bool
    let isApplied: Bool
    let onToggle: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onToggle) {
            HStack(alignment: .top, spacing: OpsekSpacing.md) {
                ProfileCheckmark(selected: isOn || isApplied)
                VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                    Text(module.localizedName)
                        .opsekFont(.labelMedium)
                        .foregroundStyle(OpsekColors.textPrimary)
                    Text(module.localizedSummary)
                        .opsekFont(.bodyMedium)
                        .lineSpacing(2)
                        .foregroundStyle(OpsekColors.textSecondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

                if isApplied {
                    ProfileBadge(L.Modules.Tag.applied, kind: .applied)
                } else if module.inRecommended {
                    ProfileBadge(L.Modules.Tag.recommended, kind: .recommended)
                } else {
                    ProfileBadge(L.Modules.Tag.strictOnly, kind: .strict)
                }
            }
            .padding(.horizontal, OpsekSpacing.md)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.row, style: .continuous)
                    .fill(rowBackground)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.14), value: isHovering)
        .animation(.easeOut(duration: 0.14), value: isOn)
        .disabled(isApplied)
        .help(helpText)
        .accessibilityLabel(Text(accessibilityName))
        .accessibilityHint(Text(module.localizedSummary))
        .accessibilityValue(Text(isOn
            ? String(localized: L.Modules.Row.a11ySelected)
            : String(localized: L.Modules.Row.a11yNotSelected)))
    }

    private var helpText: String {
        if isApplied { return String(localized: L.Modules.Row.helpAlreadyApplied) }
        return isOn
            ? String(localized: L.Modules.Row.helpRemove)
            : String(localized: L.Modules.Row.helpAdd)
    }

    private var accessibilityName: String {
        var label = "\(module.localizedName), \(tierWord)"
        if isApplied {
            label += String(localized: L.Modules.Row.a11yAppliedSuffix)
        }
        return label
    }

    private var rowBackground: Color {
        if isOn || isApplied { return OpsekColors.cream }
        if isHovering { return OpsekColors.card2 }
        return .clear
    }

    private var tierWord: String {
        module.inRecommended
            ? String(localized: L.Modules.Tag.recommended)
            : String(localized: L.Modules.Tag.strictOnly)
    }
}
