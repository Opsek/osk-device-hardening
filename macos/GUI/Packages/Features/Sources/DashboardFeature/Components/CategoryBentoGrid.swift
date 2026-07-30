import SwiftUI
import Domain
import DesignSystem

/// Right side of the status board: a 2x2 grid, one cell per dashboard
/// category, each showing passed / total, a per-category tick strip, and a
/// status chip. Purely informational; drill-down lives in the level chips
/// and the results table.
///
/// Built from explicit stacks rather than LazyVGrid: four fixed cells gain
/// nothing from laziness, and the eager layout reliably fills the width the
/// board hands it.
struct CategoryBentoGrid: View {
    let summary: SecurityAuditSummary?
    let isAuditing: Bool

    var body: some View {
        VStack(spacing: OpsekSpacing.md) {
            row([.system, .security])
            row([.network, .privacy])
        }
    }

    private func row(_ groups: [ModuleGroup]) -> some View {
        HStack(spacing: OpsekSpacing.md) {
            ForEach(groups, id: \.self) { group in
                CategoryCell(
                    group: group,
                    breakdown: breakdown(for: group),
                    results: summary?.results(in: group) ?? [],
                    hasAudit: !(summary?.isEmpty ?? true),
                    isAuditing: isAuditing
                )
            }
        }
    }

    private func breakdown(for group: ModuleGroup) -> SecurityAuditSummary.CategoryBreakdown? {
        summary?.categoryBreakdowns.first { $0.group == group }
    }
}

private struct CategoryCell: View {
    let group: ModuleGroup
    let breakdown: SecurityAuditSummary.CategoryBreakdown?
    let results: [SecurityCheckResult]
    let hasAudit: Bool
    let isAuditing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: OpsekSpacing.sm) {
                Image(systemName: group.systemImage)
                    .opsekFont(.iconSmall)
                    .foregroundStyle(OpsekColors.textMuted)
                    .accessibilityHidden(true)
                Text(group.displayName)
                    .kicker()
                    .foregroundStyle(OpsekColors.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.xs) {
                if let breakdown, breakdown.total > 0 {
                    Text("\(breakdown.passed) / \(breakdown.total)")
                        .opsekFont(.titleMedium)
                        .monospacedDigit()
                        .foregroundStyle(OpsekColors.textPrimary)
                    Text("passed")
                        .opsekFont(.monoSmall)
                        .foregroundStyle(OpsekColors.textMuted)
                } else {
                    // Quiet placeholder; never claims a result. Mid-scan the
                    // cell waits, after a scan it reports the true absence.
                    Text(placeholderText)
                        .opsekFont(.monoSmall)
                        .foregroundStyle(OpsekColors.textMuted)
                        .padding(.vertical, OpsekSpacing.xs)
                }
            }
            .padding(.top, OpsekSpacing.sm)

            TickStrip(results: results, height: 4, placeholderCount: 5)
                .padding(.top, OpsekSpacing.sm)

            Spacer(minLength: OpsekSpacing.sm)

            StatusBadge(chipText, level: chipLevel, compact: true)
        }
        .padding(OpsekSpacing.lg)
        .frame(maxWidth: .infinity, minHeight: 148, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
    }

    private var placeholderText: String {
        if isAuditing { return "waiting for results" }
        return hasAudit ? "no scored checks in this scan" : "no results yet"
    }

    private var chipText: String {
        if isAuditing { return "Checking" }
        guard let breakdown, breakdown.total > 0 else {
            return hasAudit ? "No checks" : "Awaiting scan"
        }
        if breakdown.issues == 0 { return "OK" }
        return breakdown.issues == 1 ? "1 issue" : "\(breakdown.issues) issues"
    }

    private var chipLevel: StatusBadge.Level {
        if isAuditing { return .neutral }
        guard let breakdown, breakdown.total > 0 else { return .neutral }
        return breakdown.issues == 0 ? .success : .warning
    }

    private var accessibilityText: String {
        guard let breakdown, breakdown.total > 0 else {
            return "\(group.displayName): \(hasAudit ? "no scored checks in this scan" : "no results yet")"
        }
        return "\(group.displayName): \(breakdown.passed) of \(breakdown.total) passed, \(chipText)"
    }
}

#if canImport(PreviewsMacros)
#Preview("Bento") {
    CategoryBentoGrid(
        summary: SecurityAuditSummary(results: [
            .init(level: .success, message: "FileVault enabled", category: .security),
            .init(level: .error, message: "Firewall disabled", category: .network),
            .init(level: .warning, message: "Bluetooth on", category: .network),
            .init(level: .success, message: "Siri disabled", category: .privacy)
        ]),
        isAuditing: false
    )
    .frame(width: 560)
    .padding()
    .background(OpsekColors.background)
}
#endif
