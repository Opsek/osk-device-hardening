import SwiftUI
import Domain
import DesignSystem

/// Top card of the Modules screen: preset radio rows on the left, the
/// selection counter and Apply/Clear on the right, mirroring the prototype.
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

    private var recommendedCount: Int { ModuleCatalog.recommendedSelection.count }
    private var strictCount: Int { ModuleCatalog.paranoidSelection.count }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                presetRow(
                    title: "Recommended",
                    count: "\(recommendedCount)",
                    isActive: activePreset == .recommended,
                    action: onPickRecommended
                )
                divider
                presetRow(
                    title: "Strict",
                    count: "\(strictCount)",
                    isActive: activePreset == .strict,
                    action: onPickStrict
                )
                divider
                customRow
            }
            .padding(.vertical, OpsekSpacing.sm)
            .frame(maxWidth: .infinity)

            Rectangle()
                .fill(OpsekColors.border)
                .frame(width: 1)

            selectionPanel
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

    private var divider: some View {
        Rectangle()
            .fill(OpsekColors.divider)
            .frame(height: 1)
            .padding(.horizontal, OpsekSpacing.xl)
    }

    private func presetRow(
        title: String,
        count: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: OpsekSpacing.md) {
                RadioDot(isOn: isActive)
                Text(title)
                    .opsekFont(.labelMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                Spacer()
                Text(count)
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.textMuted)
            }
            .padding(.horizontal, OpsekSpacing.xl)
            .padding(.vertical, OpsekSpacing.md)
            .background(isActive ? OpsekColors.accentWash : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }

    private var customRow: some View {
        HStack(spacing: OpsekSpacing.md) {
            Image(systemName: "slider.horizontal.3")
                .opsekFont(.iconSmall)
                .foregroundStyle(activePreset == .custom ? OpsekColors.accent : OpsekColors.textMuted)
                .frame(width: 16)
            Text("Custom")
                .opsekFont(.labelMedium)
                .foregroundStyle(activePreset == .custom ? OpsekColors.textPrimary : OpsekColors.textSecondary)
            Spacer()
            // The count only reads as meaningful while a custom set is
            // active; preset rows carry their own totals.
            Text(activePreset == .custom ? "\(customCount)" : "-")
                .opsekFont(.monoSmall)
                .foregroundStyle(OpsekColors.textMuted)
        }
        .padding(.horizontal, OpsekSpacing.xl)
        .padding(.vertical, OpsekSpacing.md)
        .background(activePreset == .custom ? OpsekColors.accentWash : Color.clear)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Custom, \(customCount) modules. Toggle modules below to build a custom set."))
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
                Text("Modules selected")
                    .kicker()
                    .foregroundStyle(OpsekColors.textMuted)
            }
            HStack(spacing: OpsekSpacing.md) {
                PrimaryButton(applyTitle, action: onApply)
                    .disabled(!canApply)
                if selectionCount > 0 {
                    Button("Clear", action: onClear)
                        .buttonStyle(.plain)
                        .opsekFont(.labelSmall)
                        .foregroundStyle(OpsekColors.textSecondary)
                }
            }
            .padding(.top, OpsekSpacing.xxs)
        }
        .padding(.horizontal, OpsekSpacing.xl)
        .padding(.vertical, OpsekSpacing.lg)
        .frame(width: 230 * uiScale, alignment: .leading)
        .frame(maxHeight: .infinity)
        .background(OpsekColors.surface)
    }
}

/// 16pt radio indicator: accent ring + dot when on, muted ring when off.
struct RadioDot: View {
    let isOn: Bool

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(isOn ? OpsekColors.accent : OpsekColors.border, lineWidth: 1.5)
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
