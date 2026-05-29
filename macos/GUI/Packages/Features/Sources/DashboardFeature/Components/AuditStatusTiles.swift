import SwiftUI
import Domain
import DesignSystem

/// Three side-by-side counters showing how many checks passed, warned, failed.
/// Each tile is a button: tapping it surfaces the matching results in a
/// detail sheet so the user can answer "what passed?" or "what's the one
/// warning?" without leaving the Dashboard.
struct AuditStatusTiles: View {
    let summary: SecurityAuditSummary
    let onSelect: (SecurityCheckLevel) -> Void

    var body: some View {
        HStack(spacing: OpsekSpacing.md) {
            tile(
                level: .success,
                title: "Passed",
                stateWord: "Passed",
                count: summary.successCount,
                color: OpsekColors.success,
                systemImage: "checkmark.shield.fill"
            )
            tile(
                level: .warning,
                title: "Warnings",
                stateWord: "Warning",
                count: summary.warningCount,
                color: OpsekColors.warning,
                systemImage: "exclamationmark.triangle.fill"
            )
            tile(
                level: .error,
                title: "Failed",
                stateWord: "Failed",
                count: summary.errorCount,
                color: OpsekColors.danger,
                systemImage: "xmark.shield.fill"
            )
        }
    }

    private func tile(
        level: SecurityCheckLevel,
        title: String,
        stateWord: String,
        count: Int,
        color: Color,
        systemImage: String
    ) -> some View {
        TileButton(
            title: title,
            stateWord: stateWord,
            count: count,
            color: color,
            systemImage: systemImage,
            action: { onSelect(level) }
        )
    }
}

/// Pulled out so we can attach `.onHover` for a calm focus halo without
/// fighting Button's default chrome.
private struct TileButton: View {
    let title: String
    let stateWord: String
    let count: Int
    let color: Color
    let systemImage: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
                HStack(spacing: OpsekSpacing.sm) {
                    Image(systemName: systemImage)
                        .foregroundStyle(color)
                        .accessibilityHidden(true)
                    Text(title)
                        .font(OpsekTypography.labelMedium)
                        .foregroundStyle(OpsekColors.textPrimary)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(OpsekTypography.iconXSmall)
                        .foregroundStyle(OpsekColors.textMuted)
                        .opacity(isHovering ? 1 : 0.5)
                        .accessibilityHidden(true)
                }
                Text("\(count)")
                    .font(OpsekTypography.titleLarge)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(OpsekSpacing.lg)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                    .fill(isHovering ? OpsekColors.surfaceElevated : OpsekColors.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                            .stroke(isHovering ? color.opacity(0.4) : OpsekColors.border, lineWidth: 1)
                    )
            )
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.15), value: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("View detailed \(title.lowercased()) results")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(stateWord), \(count)"))
        .accessibilityHint(Text("Opens detailed results"))
    }
}

#Preview {
    AuditStatusTiles(
        summary: SecurityAuditSummary(results: [
            .init(level: .success, message: "ok"),
            .init(level: .success, message: "ok"),
            .init(level: .warning, message: "warn"),
            .init(level: .error, message: "fail")
        ]),
        onSelect: { _ in }
    )
    .padding(OpsekSpacing.xl)
    .background(OpsekColors.background)
}
