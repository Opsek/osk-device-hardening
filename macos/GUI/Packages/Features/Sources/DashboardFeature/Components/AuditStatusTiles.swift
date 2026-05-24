import SwiftUI
import Domain
import DesignSystem

/// Three side-by-side counters showing how many checks passed, warned, failed.
struct AuditStatusTiles: View {
    let summary: SecurityAuditSummary?

    var body: some View {
        HStack(spacing: OpsekSpacing.md) {
            tile(
                title: "Passed",
                count: summary?.successCount ?? 0,
                color: OpsekColors.success,
                systemImage: "checkmark.shield.fill"
            )
            tile(
                title: "Warnings",
                count: summary?.warningCount ?? 0,
                color: OpsekColors.warning,
                systemImage: "exclamationmark.triangle.fill"
            )
            tile(
                title: "Failed",
                count: summary?.errorCount ?? 0,
                color: OpsekColors.danger,
                systemImage: "xmark.shield.fill"
            )
        }
    }

    private func tile(title: String, count: Int, color: Color, systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            HStack(spacing: OpsekSpacing.sm) {
                Image(systemName: systemImage)
                    .foregroundStyle(color)
                Text(title)
                    .font(OpsekTypography.labelMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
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
                .fill(OpsekColors.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
    }
}

#Preview {
    AuditStatusTiles(summary: SecurityAuditSummary(results: [
        .init(level: .success, message: "ok"),
        .init(level: .success, message: "ok"),
        .init(level: .warning, message: "warn"),
        .init(level: .error, message: "fail")
    ]))
    .padding(OpsekSpacing.xl)
    .background(OpsekColors.background)
}
