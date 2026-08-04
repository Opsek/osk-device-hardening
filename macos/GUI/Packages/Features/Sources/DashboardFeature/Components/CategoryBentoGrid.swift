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
                Text("passed")
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.textMuted)
            }
            .padding(.top, OpsekSpacing.sm)

            TickStrip(
                results: results,
                height: 4,
                placeholderCount: expectedTotal ?? 5,
                expectedCount: pendingTickCount,
                activeTick: isActive
            )
            .padding(.top, OpsekSpacing.sm)

            Spacer(minLength: OpsekSpacing.sm)

            StatusBadge(chipText, level: chipLevel, compact: true)
        }
        .padding(OpsekSpacing.lg)
        .frame(maxWidth: .infinity, minHeight: 148 * uiScale, alignment: .leading)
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

    /// "n / m passed". The denominator prefers the live breakdown once the
    /// category is complete, else the last audit's total, else what has
    /// arrived so far.
    private var valueText: String {
        let passed = breakdown?.passed ?? 0
        if let breakdown, !isAuditing {
            return "\(passed) / \(breakdown.total)"
        }
        let total = expectedTotal ?? breakdown?.total ?? 0
        return "\(passed) / \(total > 0 ? String(total) : "…")"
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
