import SwiftUI
import Domain
import DesignSystem
import Localization

/// Top card of the Modules screen: preset radio rows on the left, the
/// selection counter and Apply/Clear on the right, mirroring the handoff.
struct ProfileSelectorCard: View {
    enum Preset: Hashable {
        case recommended, strict, custom
    }

    let activePreset: Preset
    let customCount: Int
    let selectionCount: Int
    let applyTitle: String
    let canApply: Bool
    let onPickRecommended: () -> Void
    let onPickStrict: () -> Void
    let onApply: () -> Void
    let onClear: () -> Void
    @Environment(\.opsekUIScale) private var uiScale
    @State private var isClearHovering = false

    private var recommendedCount: Int { ModuleCatalog.recommendedSelection.count }
    private var strictCount: Int { ModuleCatalog.paranoidSelection.count }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                PresetRow(
                    title: String(localized: L.Modules.Preset.recommended),
                    count: "\(recommendedCount)",
                    isActive: activePreset == .recommended,
                    action: onPickRecommended
                )
                divider
                PresetRow(
                    title: String(localized: L.Modules.Preset.strict),
                    count: "\(strictCount)",
                    isActive: activePreset == .strict,
                    action: onPickStrict
                )
                divider
                customRow
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)

            Rectangle()
                .fill(OpsekColors.line08)
                .frame(width: 1)

            selectionPanel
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

    private var divider: some View {
        Rectangle()
            .fill(OpsekColors.divider)
            .frame(height: 1)
            .padding(.horizontal, 22)
    }

    /// The Custom row is a status, not a button: it lights up when the
    /// selection matches neither preset and reports how many modules the
    /// custom set holds.
    private var customRow: some View {
        HStack(spacing: 13) {
            Image(systemName: "slider.horizontal.3")
                .opsekFont(.iconMedium)
                .foregroundStyle(activePreset == .custom ? OpsekColors.accent : OpsekColors.t45)
                .frame(width: 16)
            Text(String(localized: L.Modules.Preset.custom))
                .opsekFont(.labelMedium)
                .foregroundStyle(activePreset == .custom ? OpsekColors.textPrimary : OpsekColors.t45)
                .frame(width: 118 * uiScale, alignment: .leading)
            Spacer(minLength: 0)
            // The count only reads as meaningful while a custom set is
            // active; preset rows carry their own totals.
            Text(activePreset == .custom ? "\(customCount)" : "-")
                .opsekFont(.monoSmall)
                .foregroundStyle(OpsekColors.t45)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 13)
        .background(activePreset == .custom ? OpsekColors.cream : Color.clear)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(L.Modules.Preset.customA11y(count: customCount)))
    }

    private var selectionPanel: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                Text("\(selectionCount)")
                    .opsekNumeral(30)
                    .monospacedDigit()
                    .foregroundStyle(OpsekColors.accent)
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.2), value: selectionCount)
                Text(String(localized: L.Modules.selectedKicker))
                    .kicker()
                    .foregroundStyle(OpsekColors.t45)
            }
            HStack(spacing: OpsekSpacing.md) {
                PrimaryButton(applyTitle, action: onApply)
                    .disabled(!canApply)
                if selectionCount > 0 {
                    Button(String(localized: L.Modules.clear), action: onClear)
                        .buttonStyle(.plain)
                        .focusable(false)
                        .opsekFont(.labelSmall)
                        .foregroundStyle(isClearHovering ? OpsekColors.textPrimary : OpsekColors.t55)
                        .onHover { isClearHovering = $0 }
                }
            }
            .padding(.top, 3)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .frame(width: 218 * uiScale, alignment: .leading)
        .frame(maxHeight: .infinity)
        .background(OpsekColors.card2)
    }
}

/// One clickable preset row (Recommended / Strict): 16pt radio, fixed-width
/// label, mono count. Warm `cream` when active, `card2` wash on hover.
private struct PresetRow: View {
    let title: String
    let count: String
    let isActive: Bool
    let action: () -> Void

    @Environment(\.opsekUIScale) private var uiScale
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                RadioDot(isOn: isActive)
                Text(title)
                    .opsekFont(.labelMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .frame(width: 118 * uiScale, alignment: .leading)
                Spacer(minLength: 0)
                Text(count)
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.t45)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 13)
            .background(rowBackground)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .animation(.easeOut(duration: 0.15), value: isActive)
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }

    private var rowBackground: Color {
        if isActive { return OpsekColors.cream }
        if isHovering { return OpsekColors.card2 }
        return .clear
    }
}

/// 16pt radio indicator: accent ring + dot when on, line28 ring when off.
struct RadioDot: View {
    let isOn: Bool

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(isOn ? OpsekColors.accent : OpsekColors.line28, lineWidth: 1.5)
            if isOn {
                Circle()
                    .fill(OpsekColors.accent)
                    .frame(width: 8, height: 8)
            }
        }
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
    }
}
