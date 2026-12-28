import SwiftUI
import Domain
import Localization

/// Keep preset selection, the current count and the action in one place.
/// Custom describes a manual selection and is never a third preset button.
public struct ProfileToolbar<Actions: View>: View {
    public enum Content { case modules, payloads }

    @Environment(\.opsekUIScale) private var uiScale
    private let content: Content
    private let mode: ProfileMode
    private let recommendedCount: Int
    private let strictCount: Int
    private let selectedCount: Int
    private let chooseRecommended: () -> Void
    private let chooseStrict: () -> Void
    private let actions: Actions

    public init(
        content: Content, mode: ProfileMode,
        recommendedCount: Int, strictCount: Int, selectedCount: Int,
        chooseRecommended: @escaping () -> Void, chooseStrict: @escaping () -> Void,
        @ViewBuilder actions: () -> Actions
    ) {
        self.content = content
        self.mode = mode
        self.recommendedCount = recommendedCount
        self.strictCount = strictCount
        self.selectedCount = selectedCount
        self.chooseRecommended = chooseRecommended
        self.chooseStrict = chooseStrict
        self.actions = actions()
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: OpsekSpacing.lg) {
                presets
                Spacer(minLength: 0)
                summary
                divider
                buttons
            }
            VStack(alignment: .leading, spacing: OpsekSpacing.md) {
                presets
                HStack(spacing: OpsekSpacing.lg) {
                    summary
                    Spacer(minLength: 0)
                    buttons
                }
            }
        }
        .padding(.horizontal, OpsekSpacing.lg * uiScale)
        .padding(.vertical, OpsekSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .opsekPanel()
    }

    private var presets: some View {
        HStack(spacing: OpsekSpacing.xs) {
            preset(content == .modules ? L.Modules.Preset.recommended : L.MDM.recommended,
                   count: recommendedCount, active: mode == .recommended, action: chooseRecommended)
            preset(content == .modules ? L.Modules.Preset.strict : L.MDM.strict,
                   count: strictCount, active: mode == .strict, action: chooseStrict)
        }
        .fixedSize()
    }

    private func preset(_ title: LocalizedStringResource, count: Int, active: Bool,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: OpsekSpacing.sm * uiScale) {
                Image(systemName: active ? "record.circle" : "circle")
                    .opsekFont(.iconMedium)
                    .foregroundStyle(active ? OpsekColors.warning : OpsekColors.textSecondary)
                    .accessibilityHidden(true)
                Text(title)
                    .opsekFont(.labelMedium)
                Text("\(count)")
                    .opsekFont(.labelSmall)
                    .monospacedDigit()
                    .foregroundStyle(OpsekColors.textSecondary)
            }
            .foregroundStyle(OpsekColors.textPrimary)
            .padding(.horizontal, OpsekSpacing.md * uiScale)
            .frame(minHeight: OpsekButtonSize.sm.height * uiScale)
            .background(active ? OpsekColors.cream : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: OpsekButtonSize.sm.radius * uiScale, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: OpsekButtonSize.sm.radius * uiScale, style: .continuous)
                    .strokeBorder(active ? OpsekColors.accent.opacity(0.55) : OpsekColors.border)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text("\(count)"))
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }

    var selectionCount: some View {
        HStack(alignment: .center, spacing: OpsekSpacing.xs) {
            Text("\(selectedCount)")
                .opsekNumeral(25)
                .foregroundStyle(OpsekColors.textPrimary)
            if content == .payloads {
                Text("/ \(strictCount)").opsekFont(.bodyMedium)
            }
        }
        .monospacedDigit()
    }

    private var summary: some View {
        HStack(spacing: OpsekSpacing.sm) {
            selectionCount
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                if mode == .custom {
                    Text(content == .modules ? L.Modules.Preset.custom : L.MDM.custom)
                        .opsekFont(.labelMedium)
                        .foregroundStyle(OpsekColors.textPrimary)
                }
                Text(content == .modules ? L.Modules.selectedKicker : L.MDM.payloadsSelected)
                    .opsekFont(.bodyEmphasis)
            }
        }
        .foregroundStyle(OpsekColors.textSecondary)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    private var divider: some View {
        Rectangle().fill(OpsekColors.border).frame(width: 1, height: 30 * uiScale)
    }

    private var buttons: some View {
        HStack(spacing: OpsekSpacing.sm * uiScale) { actions }.fixedSize()
    }
}

/// Shared selection styling for system settings and MDM payloads.
public struct ProfileCheckmark: View {
    @Environment(\.opsekUIScale) private var scale
    private let selected: Bool

    public init(selected: Bool) { self.selected = selected }

    public var body: some View {
        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 17 * scale, weight: .medium))
            .symbolRenderingMode(.monochrome)
            .foregroundStyle(selected ? OpsekColors.selectionMark : OpsekColors.textSecondary)
            .frame(width: 20 * scale, height: 20 * scale)
            .accessibilityHidden(true)
    }
}

public struct ProfileBadge: View {
    public enum Kind { case recommended, strict, applied }

    private let title: LocalizedStringResource
    private let kind: Kind

    public init(_ title: LocalizedStringResource, kind: Kind) {
        self.title = title
        self.kind = kind
    }

    public var body: some View {
        let color = kind == .strict ? OpsekColors.amber1 : OpsekColors.success
        Text(title)
            .opsekStatusLabel(foreground: color, background: kind == .strict ? OpsekColors.strictWash : color.opacity(0.10))
            .fixedSize()
    }
}
