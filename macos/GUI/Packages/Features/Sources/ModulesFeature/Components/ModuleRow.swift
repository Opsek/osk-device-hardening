import SwiftUI
import Domain
import DesignSystem

/// One module line: round check, name, tier tag, applied chip, summary.
/// Selected rows sit on the warm cream wash, mirroring the handoff.
struct ModuleRow: View {
    let module: HardeningModule
    let isOn: Bool
    let isApplied: Bool
    let onToggle: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onToggle) {
            HStack(alignment: .top, spacing: 11) {
                CheckDot(isOn: isOn || isApplied)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                    HStack(spacing: 7) {
                        Text(module.displayName)
                            .opsekFont(.labelSmall)
                            .foregroundStyle(OpsekColors.textPrimary)
                        tierTag
                        if isApplied {
                            chip(
                                "applied",
                                foreground: OpsekColors.success,
                                background: OpsekColors.success.opacity(0.12)
                            )
                        }
                    }
                    Text(module.summary)
                        .opsekFont(.caption)
                        .lineSpacing(3)
                        .foregroundStyle(OpsekColors.t55)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, OpsekSpacing.sm)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.row, style: .continuous)
                    .fill(rowBackground)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.14), value: isHovering)
        .animation(.easeOut(duration: 0.14), value: isOn)
        .disabled(isApplied)
        .help(isApplied ? "Already applied" : (isOn ? "Remove from selection" : "Add to selection"))
        .accessibilityLabel(Text("\(module.displayName), \(tierWord)\(isApplied ? ", applied" : "")"))
        .accessibilityValue(Text(isOn || isApplied ? "selected" : "not selected"))
    }

    private var rowBackground: Color {
        if isOn || isApplied { return OpsekColors.cream }
        if isHovering { return OpsekColors.card2 }
        return .clear
    }

    private var tierWord: String {
        module.inRecommended ? "Recommended" : "Strict only"
    }

    private var tierTag: some View {
        chip(
            tierWord,
            foreground: module.inRecommended ? OpsekColors.success : OpsekColors.warning,
            background: module.inRecommended
                ? OpsekColors.success.opacity(0.12)
                : OpsekColors.accent.opacity(0.14)
        )
    }

    /// Tier / applied chip, straight from the handoff: mono 9/600 caps with
    /// .09em tracking on a pill tinted by the state colour.
    private func chip(_ title: String, foreground: Color, background: Color) -> some View {
        Text(title)
            .opsekFont(.chipTiny)
            .textCase(.uppercase)
            .tracking(0.8)
            .lineLimit(1)
            .foregroundStyle(foreground)
            .padding(.horizontal, OpsekSpacing.sm)
            .padding(.vertical, 2)
            .background(Capsule().fill(background))
    }
}

private extension OpsekFontStyle {
    /// Chip mono: 9pt semibold JetBrains Mono (handoff tier/applied pills).
    static let chipTiny = OpsekFontStyle(
        size: 9,
        weight: .semibold,
        design: .monospaced,
        relativeTo: .caption2
    )
}

/// 17pt round checkbox: accent fill + white mark when on, card fill with a
/// line22 ring when off.
struct CheckDot: View {
    let isOn: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(isOn ? OpsekColors.accent : OpsekColors.surfaceElevated)
            Circle()
                .strokeBorder(isOn ? OpsekColors.accent : OpsekColors.line22, lineWidth: 1.5)
            if isOn {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(OpsekColors.textOnAccent)
            }
        }
        .frame(width: 17, height: 17)
        .accessibilityHidden(true)
    }
}
