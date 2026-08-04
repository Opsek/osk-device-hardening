import SwiftUI
import Domain
import DesignSystem

/// Right side of the status board: a 2x2 grid, one cell per dashboard
/// category, each showing passed / total, a per-category tick strip, and a
/// status chip that walks the prototype's lifecycle:
/// Not run, then Queued / Scanning… / partial counts while the scan runs,
/// then OK or "N issues" once it completes.
struct CategoryBentoGrid: View {
    /// Summary to render: the partial live summary during a scan, else the
    /// last full audit.
    let summary: SecurityAuditSummary?
    /// Last completed audit, kept during a re-scan so the cells know the
    /// expected per-category totals before all rows have arrived.
    let lastSummary: SecurityAuditSummary?
    let isAuditing: Bool
    /// Category of the newest live row; that cell shows "Scanning…".
    let activeGroup: ModuleGroup?

    var body: some View {
        VStack(spacing: OpsekSpacing.md) {
            row([.system, .security])
            row([.network, .privacy])
        }
        .frame(maxHeight: .infinity)
    }

    private func row(_ groups: [ModuleGroup]) -> some View {
        HStack(spacing: OpsekSpacing.md) {
            ForEach(groups, id: \.self) { group in
                CategoryCell(
                    group: group,
                    breakdown: breakdown(for: group, in: summary),
                    expectedTotal: breakdown(for: group, in: lastSummary)?.total,
                    results: summary?.results(in: group) ?? [],
                    hasAudit: !(summary?.isEmpty ?? true),
                    isAuditing: isAuditing,
                    isActive: isAuditing && activeGroup == group
                )
            }
        }
    }

    private func breakdown(
        for group: ModuleGroup,
        in summary: SecurityAuditSummary?
    ) -> SecurityAuditSummary.CategoryBreakdown? {
        summary?.categoryBreakdowns.first { $0.group == group }
    }
}

private struct CategoryCell: View {
    /// Idle placeholder totals, matching the prototype's board before the
    /// first scan (0 / 5, 0 / 5, 0 / 6, 0 / 4). Replaced by real totals as
    /// soon as an audit has run.
    private static let defaultExpected: [ModuleGroup: Int] = [
        .system: 5, .security: 5, .network: 6, .privacy: 4,
    ]

    let group: ModuleGroup
    let breakdown: SecurityAuditSummary.CategoryBreakdown?
    /// Total from the last completed audit, when known. Lets a mid-scan cell
    /// render "1 / 6" instead of counting up its denominator.
    let expectedTotal: Int?
    let results: [SecurityCheckResult]
    let hasAudit: Bool
    let isAuditing: Bool
    let isActive: Bool

    @Environment(\.opsekUIScale) private var uiScale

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
                Text(valueText)
                    .opsekFont(.titleMedium)
                    .monospacedDigit()
                    .foregroundStyle(OpsekColors.textPrimary)
                if !isEmptyAfterScan {
                    Text("passed")
                        .opsekFont(.monoSmall)
                        .foregroundStyle(OpsekColors.textMuted)
                }
            }
            .padding(.top, OpsekSpacing.sm)

            TickStrip(
                results: results,
                height: 4,
                placeholderCount: fallbackTotal,
                expectedCount: pendingTickCount,
                activeTick: isActive
            )
            .padding(.top, OpsekSpacing.sm)

            Spacer(minLength: OpsekSpacing.sm)

            StatusBadge(chipText, level: chipLevel, compact: true)
        }
        .padding(.horizontal, OpsekSpacing.lg)
        .padding(.vertical, OpsekSpacing.md)
        .frame(maxWidth: .infinity, minHeight: 104 * uiScale, maxHeight: .infinity, alignment: .leading)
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

    /// Last audit's total when known, else the prototype's idle default.
    private var fallbackTotal: Int {
        if let expectedTotal, expectedTotal > 0 { return expectedTotal }
        return Self.defaultExpected[group] ?? 5
    }

    /// A finished scan attributed no scored checks to this category.
    private var isEmptyAfterScan: Bool {
        !isAuditing && hasAudit && (breakdown?.total ?? 0) == 0
    }

    /// "n / m passed". The denominator prefers the live breakdown once the
    /// category is complete, else the last audit's total, else the idle
    /// default. A category with no scored checks shows a quiet dot instead
    /// of a confusing "0 / 0".
    private var valueText: String {
        if isEmptyAfterScan { return "·" }
        let passed = breakdown?.passed ?? 0
        if let breakdown, breakdown.total > 0, !isAuditing {
            return "\(passed) / \(breakdown.total)"
        }
        if isAuditing {
            let total = expectedTotal ?? max(breakdown?.total ?? 0, 1)
            return "\(passed) / \(total)"
        }
        return "0 / \(fallbackTotal)"
    }

    /// During a scan, pad the strip up to the expected total so bars fill
    /// left to right as rows land.
    private var pendingTickCount: Int? {
        guard isAuditing else { return nil }
        guard let expectedTotal else { return nil }
        return max(expectedTotal, results.count)
    }

    private var chipText: String {
        if isAuditing {
            if isActive { return "Scanning…" }
            guard let breakdown, breakdown.total > 0 else { return "Queued" }
            if let expectedTotal, breakdown.total < expectedTotal {
                return "\(breakdown.total) / \(expectedTotal)"
            }
            if let expectedTotal, breakdown.total >= expectedTotal {
                if breakdown.issues == 0 { return "OK" }
                return breakdown.issues == 1 ? "1 issue" : "\(breakdown.issues) issues"
            }
            return "\(breakdown.passed) / \(breakdown.total)"
        }
        if isEmptyAfterScan { return "No checks" }
        guard let breakdown, breakdown.total > 0 else { return "Not run" }
        if breakdown.issues == 0 { return "OK" }
        return breakdown.issues == 1 ? "1 issue" : "\(breakdown.issues) issues"
    }

    private var chipLevel: StatusBadge.Level {
        if isAuditing {
            if isActive { return .warning }
            if let breakdown, let expectedTotal, breakdown.total >= expectedTotal, expectedTotal > 0 {
                return breakdown.issues == 0 ? .success : .warning
            }
            return .neutral
        }
        guard let breakdown, breakdown.total > 0 else { return .neutral }
        return breakdown.issues == 0 ? .success : .warning
    }

    private var accessibilityText: String {
        guard let breakdown, breakdown.total > 0 else {
            return "\(group.displayName): \(chipText)"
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
        lastSummary: nil,
        isAuditing: false,
        activeGroup: nil
    )
    .frame(width: 560)
    .padding()
    .background(OpsekColors.background)
}
#endif
