import SwiftUI
import Domain
import DesignSystem

/// Right side of the status board: a 2x2 grid, one cell per dashboard
/// category, each showing passed / total, a per-category tick strip, and a
/// status chip. Purely informational; drill-down lives in the level chips
/// and the results table.
struct CategoryBentoGrid: View {
    let summary: SecurityAuditSummary?
    let isAuditing: Bool

    private let columns = [
        GridItem(.flexible(), spacing: OpsekSpacing.md),
        GridItem(.flexible(), spacing: OpsekSpacing.md)
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: OpsekSpacing.md) {
            ForEach(orderedGroups, id: \.self) { group in
                CategoryCell(
                    group: group,
                    breakdown: breakdown(for: group),
                    results: summary?.results(in: group) ?? [],
                    isAuditing: isAuditing
                )
            }
        }
    }

    private var orderedGroups: [ModuleGroup] {
        ModuleGroup.allCases.sorted { $0.ordinal < $1.ordinal }
    }

    private func breakdown(for group: ModuleGroup) -> SecurityAuditSummary.CategoryBreakdown? {
        summary?.categoryBreakdowns.first { $0.group == group }
    }
}

private struct CategoryCell: View {
    let group: ModuleGroup
    let breakdown: SecurityAuditSummary.CategoryBreakdown?
    let results: [SecurityCheckResult]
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
                    // Idle placeholder: quiet, no "passed" suffix so the cell
                    // never claims a result before the first scan.
                    Text("no results yet")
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
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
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

    private var chipText: String {
        if isAuditing { return "Checking" }
        guard let breakdown, breakdown.total > 0 else { return "Awaiting scan" }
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
            return "\(group.displayName): no results yet"
        }
        return "\(group.displayName): \(breakdown.passed) of \(breakdown.total) passed, \(chipText)"
    }
}

#if canImport(PreviewsMacros)
#Preview("Bento") {
    CategoryBentoGrid(
        summary: SecurityAuditSummary(results: [
            .init(level: .success, message: "Software update on", category: .system),
            .init(level: .success, message: "Hibernate secure", category: .system),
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
