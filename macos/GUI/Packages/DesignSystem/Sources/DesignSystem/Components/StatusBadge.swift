import SwiftUI

/// Visual tag for a status level: success, warning, danger, or neutral.
/// The regular size pairs the color with an icon, so colorblind users can
/// still tell the states apart. The compact size has no icon. Only its color
/// and text carry the state.
///
/// Two sizes:
///   - regular (default): standalone rows and interactive chips.
///   - compact: dense surfaces (stat cells, table rows, footers) where the
///     badge must sit below kickers and values in the hierarchy. Rendered
///     as small uppercase mono, mirroring table headers.
public struct StatusBadge: View {
    public enum Level {
        case success, warning, danger, neutral
    }

    private let text: String
    private let level: Level
    private let compact: Bool

    public init(_ text: String, level: Level, compact: Bool = false) {
        self.text = text
        self.level = level
        self.compact = compact
    }

    public var body: some View {
        HStack(spacing: OpsekSpacing.xs) {
            // The prototype's chips are text-only pills: uppercase mono text
            // carries the state, the tint carries the tone. The icon only
            // appears on the regular size, where the pill stands alone.
            if !compact {
                Image(systemName: iconName)
                    .font(.caption2)
            }
            if compact {
                Text(text)
                    .opsekFont(.monoSmall)
                    .textCase(.uppercase)
                    .tracking(0.8)
                    .lineLimit(1)
            } else {
                Text(text)
                    .opsekFont(.labelSmall)
            }
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, compact ? OpsekSpacing.sm + 1 : OpsekSpacing.sm)
        .padding(.vertical, compact ? OpsekSpacing.xxs + 1 : OpsekSpacing.xxs)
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

    // Neutral uses the overlay tint rather than the elevated surface so the
    // pill stays visible when the badge sits ON an elevated card.
    private var background: Color {
        switch level {
        case .success: return OpsekColors.success.opacity(0.12)
        case .warning: return OpsekColors.warning.opacity(0.12)
        case .danger: return OpsekColors.danger.opacity(0.14)
        case .neutral: return OpsekColors.surfaceOverlay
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
        HStack(spacing: OpsekSpacing.sm) {
            StatusBadge("OK", level: .success, compact: true)
            StatusBadge("3 issues", level: .warning, compact: true)
            StatusBadge("Critical", level: .danger, compact: true)
            StatusBadge("Awaiting scan", level: .neutral, compact: true)
        }
    }
    .padding(OpsekSpacing.xl)
    .background(OpsekColors.background)
}
#endif
