import SwiftUI
import Domain
import DesignSystem

/// Passed / Warnings / Failed summary. Rendered as ONE segmented strip rather
/// than three identical stat cards: a single cohesive element reads as less
/// templated than a repeated card grid, and keeps the dashboard's visual weight
/// on the score gauge above it. Each segment is still a button that opens the
/// matching results in a detail sheet.
struct AuditStatusTiles: View {
    let summary: SecurityAuditSummary
    let onSelect: (SecurityCheckLevel) -> Void

    var body: some View {
        HStack(spacing: 0) {
            segment(
                level: .success,
                stateWord: "Passed",
                count: summary.successCount,
                color: OpsekColors.success,
                systemImage: "checkmark.shield.fill"
            )
            divider
            segment(
                level: .warning,
                stateWord: "Warning",
                count: summary.warningCount,
                color: OpsekColors.warning,
                systemImage: "exclamationmark.triangle.fill"
            )
            divider
            segment(
                level: .error,
                stateWord: "Failed",
                count: summary.errorCount,
                color: OpsekColors.danger,
                systemImage: "xmark.shield.fill"
            )
        }
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous))
    }

    private var divider: some View {
        Rectangle()
            .fill(OpsekColors.border)
            .frame(width: 1)
            .accessibilityHidden(true)
    }

    private func segment(
        level: SecurityCheckLevel,
        stateWord: String,
        count: Int,
        color: Color,
        systemImage: String
    ) -> some View {
        SegmentButton(
            stateWord: stateWord,
            count: count,
            color: color,
            systemImage: systemImage,
            action: { onSelect(level) }
        )
    }
}

/// One segment. Pulled out so each carries its own hover state for the focus
/// highlight without fighting Button's default chrome.
private struct SegmentButton: View {
    let stateWord: String
    let count: Int
    let color: Color
    let systemImage: String
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: OpsekSpacing.sm) {
                Image(systemName: systemImage)
                    .foregroundStyle(color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(count)")
                        .opsekFont(.titleMedium)
                        .foregroundStyle(OpsekColors.textPrimary)
                        .monospacedDigit()
                    Text(stateWord == "Warning" ? "Warnings" : stateWord)
                        .opsekFont(.caption)
                        .foregroundStyle(OpsekColors.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(OpsekSpacing.lg)
            .background(isHovering ? OpsekColors.surfaceElevated : Color.clear)
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.15), value: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("View detailed \(stateWord.lowercased()) results")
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
