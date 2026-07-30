import SwiftUI
import Domain
import DesignSystem

/// One module line: round check, name, tier tag, applied chip, summary.
/// Selected rows sit on the warm accent wash, mirroring the prototype.
struct ModuleRow: View {
    let module: HardeningModule
    let isOn: Bool
    let isApplied: Bool
    let onToggle: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onToggle) {
            HStack(alignment: .top, spacing: OpsekSpacing.md) {
                CheckDot(isOn: isOn || isApplied)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                    HStack(spacing: OpsekSpacing.sm) {
                        Text(module.displayName)
                            .opsekFont(.labelSmall)
                            .foregroundStyle(OpsekColors.textPrimary)
                        tierTag
                        if isApplied {
                            Text("applied")
                                .opsekFont(.monoSmall)
                                .textCase(.uppercase)
                                .tracking(0.8)
                                .foregroundStyle(OpsekColors.success)
                                .padding(.horizontal, OpsekSpacing.sm)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(OpsekColors.success.opacity(0.12)))
                        }
                    }
                    Text(module.summary)
                        .opsekFont(.caption)
                        .foregroundStyle(OpsekColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, OpsekSpacing.md)
            .padding(.vertical, OpsekSpacing.sm)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                    .fill(rowBackground)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.14), value: isHovering)
        .disabled(isApplied)
        .help(isApplied ? "Already applied" : (isOn ? "Remove from selection" : "Add to selection"))
        .accessibilityLabel(Text("\(module.displayName), \(tierWord)\(isApplied ? ", applied" : "")"))
        .accessibilityValue(Text(isOn || isApplied ? "selected" : "not selected"))
    }

    private var rowBackground: Color {
        if isOn || isApplied { return OpsekColors.accentWash }
        if isHovering { return OpsekColors.surface }
        return .clear
    }

    private var tierWord: String {
        module.inRecommended ? "Recommended" : "Strict only"
    }

    private var tierTag: some View {
        Text(tierWord)
            .opsekFont(.monoSmall)
            .textCase(.uppercase)
            .tracking(0.8)
            .lineLimit(1)
            .foregroundStyle(module.inRecommended ? OpsekColors.success : OpsekColors.warning)
            .padding(.horizontal, OpsekSpacing.sm)
            .padding(.vertical, 2)
            .background(
                Capsule().fill(
                    (module.inRecommended ? OpsekColors.success : OpsekColors.warning).opacity(0.12)
                )
            )
    }
}

/// 17pt round checkbox: accent fill + ink mark when on.
struct CheckDot: View {
    let isOn: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(isOn ? OpsekColors.accent : Color.clear)
            Circle()
                .strokeBorder(isOn ? OpsekColors.accent : OpsekColors.border, lineWidth: 1.5)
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
