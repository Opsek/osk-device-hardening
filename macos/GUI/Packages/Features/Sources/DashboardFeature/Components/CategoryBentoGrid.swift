import SwiftUI
import Domain
import DesignSystem
import Localization

/// Right side of the status board: a 2x2 grid (13px gutters), one cell per
/// dashboard category, each showing passed / total, a per-category tick
/// strip, and a status chip that walks the prototype's lifecycle:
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
        VStack(spacing: 13) {
            row([.system, .security])
            row([.network, .privacy])
        }
        .frame(maxHeight: .infinity)
    }

    private func row(_ groups: [ModuleGroup]) -> some View {
        HStack(spacing: 13) {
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

    /// Handoff value numerals: 21px Inter ExtraBold (between the 17 and 25
    /// title tokens).
    private static let valueFont = OpsekFontStyle(size: 21, weight: .heavy, relativeTo: .title2)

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
            HStack(spacing: 7) {
                Image(systemName: group.systemImage)
                    .opsekFont(.iconMedium)
                    .foregroundStyle(OpsekColors.t55)
                    .accessibilityHidden(true)
                Text(localizedGroupName)
                    .kicker()
                    .foregroundStyle(OpsekColors.t55)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(valueText)
                    .opsekFont(Self.valueFont)
                    .monospacedDigit()
                    .foregroundStyle(OpsekColors.textPrimary)
                if !isEmptyAfterScan {
                    Text(String(localized: L.Dashboard.passedWord))
                        .opsekFont(.monoSmall)
                        .foregroundStyle(OpsekColors.textMuted)
                }
            }
            .padding(.top, 5)

            TickStrip(
                results: results,
                height: 4,
                placeholderCount: fallbackTotal,
                expectedCount: pendingTickCount,
                activeTick: isActive
            )
            .padding(.top, 7)
            .padding(.bottom, 8)

            Spacer(minLength: OpsekSpacing.sm)

            DashChip(chipText, foreground: chipForeground, background: chipBackground)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, minHeight: 104 * uiScale, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
    }

    private var localizedGroupName: String {
        switch group {
        case .system: return String(localized: L.Dashboard.Category.system)
        case .security: return String(localized: L.Dashboard.Category.security)
        case .network: return String(localized: L.Dashboard.Category.network)
        case .privacy: return String(localized: L.Dashboard.Category.privacy)
        }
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
            if isActive { return String(localized: L.Dashboard.Chip.scanning) }
            guard let breakdown, breakdown.total > 0 else { return String(localized: L.Dashboard.Chip.queued) }
            if let expectedTotal, breakdown.total < expectedTotal {
                return "\(breakdown.total) / \(expectedTotal)"
            }
            if let expectedTotal, breakdown.total >= expectedTotal {
                if breakdown.issues == 0 { return String(localized: L.Dashboard.Chip.ok) }
                return breakdown.issues == 1
                    ? String(localized: L.Dashboard.Chip.oneIssue)
                    : String(format: String(localized: L.Dashboard.Chip.issues), locale: .current, breakdown.issues)
            }
            return "\(breakdown.passed) / \(breakdown.total)"
        }
        if isEmptyAfterScan { return String(localized: L.Dashboard.Chip.noChecks) }
        guard let breakdown, breakdown.total > 0 else { return String(localized: L.Dashboard.Chip.notRun) }
        if breakdown.issues == 0 { return String(localized: L.Dashboard.Chip.ok) }
        return breakdown.issues == 1
            ? String(localized: L.Dashboard.Chip.oneIssue)
            : String(format: String(localized: L.Dashboard.Chip.issues), locale: .current, breakdown.issues)
    }

    /// Handoff chip foregrounds: accent while scanning, success/warning once
    /// the category completes, quiet t55 for queued, partial and not-run.
    private var chipForeground: Color {
        if isAuditing {
            if isActive { return OpsekColors.accent }
            if let breakdown, let expectedTotal, breakdown.total >= expectedTotal, expectedTotal > 0 {
                return breakdown.issues == 0 ? OpsekColors.success : OpsekColors.warning
            }
            return OpsekColors.t55
        }
        guard let breakdown, breakdown.total > 0 else { return OpsekColors.t55 }
        return breakdown.issues == 0 ? OpsekColors.success : OpsekColors.warning
    }

    /// Handoff chip tints: accent washes (12% active, 14% issues), success
    /// at 12%, neutral fill06.
    private var chipBackground: Color {
        if isAuditing {
            if isActive { return OpsekColors.accent.opacity(0.12) }
            if let breakdown, let expectedTotal, breakdown.total >= expectedTotal, expectedTotal > 0 {
                return breakdown.issues == 0
                    ? OpsekColors.success.opacity(0.12)
                    : OpsekColors.accent.opacity(0.14)
            }
            return OpsekColors.fill06
        }
        guard let breakdown, breakdown.total > 0 else { return OpsekColors.fill06 }
        return breakdown.issues == 0
            ? OpsekColors.success.opacity(0.12)
            : OpsekColors.accent.opacity(0.14)
    }

    private var accessibilityText: String {
        guard let breakdown, breakdown.total > 0 else {
            return String(
                format: String(localized: L.Dashboard.categoryA11ySimple),
                locale: .current,
                localizedGroupName,
                chipText
            )
        }
        return String(
            format: String(localized: L.Dashboard.categoryA11y),
            locale: .current,
            localizedGroupName,
            breakdown.passed,
            breakdown.total,
            chipText
        )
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
