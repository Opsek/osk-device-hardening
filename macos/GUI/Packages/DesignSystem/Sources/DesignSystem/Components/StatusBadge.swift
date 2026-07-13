import SwiftUI

/// Visual tag indicating a binary or tri-state status (granted/denied/unknown
/// or ok/warning/error). Uses both color *and* shape so colorblind users
/// can still distinguish states.
public struct StatusBadge: View {
    public enum Level {
        case success, warning, danger, neutral
    }

    private let text: String
    private let level: Level

    public init(_ text: String, level: Level) {
        self.text = text
        self.level = level
    }

    public var body: some View {
        HStack(spacing: OpsekSpacing.xs) {
            Image(systemName: iconName)
                .font(.caption2)
            Text(text)
                .opsekFont(.labelSmall)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, OpsekSpacing.sm)
        .padding(.vertical, OpsekSpacing.xxs)
        .background(
            Capsule().fill(background)
        )
    }

    private var iconName: String {
        switch level {
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .danger: return "xmark.octagon.fill"
        case .neutral: return "circle"
        }
    }

    private var foreground: Color {
        switch level {
        case .success: return OpsekColors.success
        case .warning: return OpsekColors.warning
        case .danger: return OpsekColors.danger
        case .neutral: return OpsekColors.textSecondary
        }
    }

    private var background: Color {
        switch level {
        case .success: return OpsekColors.success.opacity(0.12)
        case .warning: return OpsekColors.warning.opacity(0.12)
        case .danger: return OpsekColors.danger.opacity(0.14)
        case .neutral: return OpsekColors.surfaceElevated
        }
    }
}

#if canImport(PreviewsMacros)
#Preview("StatusBadge") {
    VStack(spacing: OpsekSpacing.md) {
        StatusBadge("OK", level: .success)
        StatusBadge("Warning", level: .warning)
        StatusBadge("Fail", level: .danger)
        StatusBadge("Unknown", level: .neutral)
    }
    .padding(OpsekSpacing.xl)
    .background(OpsekColors.background)
}
#endif
