import SwiftUI
import Domain
import DesignSystem
import Localization

// MARK: - Handoff type styles
//
// The styles are too specific for the shared tokens. They are file-scoped
// so the table and its rows can both use them.

/// Table header font. The handoff tracking is .14em, so 1.26pt at size 9.
private let resultsHeaderFont = OpsekFontStyle(
    size: 9, weight: .medium, design: .monospaced, relativeTo: .caption2
)
private let importancePillFont = OpsekFontStyle(
    size: 9, weight: .semibold, design: .monospaced, relativeTo: .caption2
)
private let allPassFont = OpsekFontStyle(
    size: 10, weight: .semibold, design: .monospaced, relativeTo: .caption2
)
private let allPassIconFont = OpsekFontStyle(
    size: 13, weight: .semibold, relativeTo: .caption, usesSystemFont: true
)

/// Bottom card of the status board, with the columns Check, Location,
/// Category, and Importance. While a scan runs, the card shows a rolling
/// feed of the last few rows with PASS and FAIL chips. After the scan, it
/// lists every scored check with its severity chip. Clicking a row expands
/// its remediation from `CheckRemediationCatalog`.
///
/// The footer shows one next step at a time. During the scan, a spinner and
/// a progress caption sit on the left, and an accent line grows along the
/// card's bottom edge. After the scan, the "Fix N findings" button hands the
/// failing modules to the Modules screen, or the green "All N checks passed"
/// pill appears after a clean scan.
struct AuditResultsTable: View {
    let summary: SecurityAuditSummary?
    /// Rows received so far by the in-flight scan.
    let liveResults: [SecurityCheckResult]
    let isAuditing: Bool
    /// Estimated scored-check total for the running scan. It drives the
    /// footer percent and the progress line.
    let expectedCheckCount: Int
    let onFixFindings: () -> Void

    @State private var expandedRowID: UUID?
    @Environment(\.opsekUIScale) private var uiScale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerRow
            bodyViewport
            footerRow
        }
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
        // The run line is drawn before the clip so it follows the card's
        // rounded corners instead of overflowing past the radius.
        .overlay(alignment: .bottomLeading) { scanProgressLine }
        .clipShape(RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous))
        .animation(.linear(duration: 0.2), value: scanProgress)
    }

    private var findingsCount: Int {
        guard let summary else { return 0 }
        return summary.results.filter { $0.level == .error || $0.level == .warning }.count
    }

    // MARK: - Sections

    /// The trailing padding is 25 against the rows' 16. The extra space makes
    /// up for the scroll gutter, so the Importance column stays aligned over
    /// the scrollable rows.
    private var headerRow: some View {
        HStack(spacing: OpsekSpacing.md) {
            Text(String(localized: L.Dashboard.tableCheck)).frame(width: 218 * uiScale, alignment: .leading)
            Text(String(localized: L.Dashboard.tableLocation)).frame(maxWidth: .infinity, alignment: .leading)
            Text(String(localized: L.Dashboard.tableCategory)).frame(maxWidth: .infinity, alignment: .leading)
            Text(String(localized: L.Dashboard.tableImportance)).frame(width: 96 * uiScale, alignment: .center)
        }
        .opsekFont(resultsHeaderFont)
        .textCase(.uppercase)
        .tracking(1.26)
        .foregroundStyle(OpsekColors.t45)
        .padding(.leading, 16 * uiScale)
        .padding(.trailing, 25 * uiScale)
        .frame(height: 30 * uiScale)
    }

    /// Results area that fills the height the card gets. The board has a
    /// fixed layout, so that height is the window height left after the hero
    /// band, the same in every state. The minimum height guards only the
    /// smallest windows. The finished list scrolls inside.
    private var bodyViewport: some View {
        Group {
            if isAuditing {
                if liveResults.isEmpty {
                    // The prototype leaves the viewport blank while the
                    // first rows are still on their way.
                    Color.clear
                } else {
                    liveRows
                }
            } else if let summary, !summary.isEmpty {
                ScrollView(.vertical) {
                    doneRows(summary)
                        .opsekOverlayScrollers()
                }
            } else {
                pendingState
            }
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 120 * uiScale, maxHeight: .infinity)
        .clipped()
    }

    /// Rolling feed while the scan runs: as many trailing rows as fit the
    /// viewport, binary PASS / FAIL, no scroll bar.
    private var liveRows: some View {
        GeometryReader { proxy in
            let capacity = max(Int(proxy.size.height / (36 * uiScale)), 1)
            VStack(spacing: 0) {
                ForEach(liveResults.suffix(capacity)) { result in
                    CheckRow(
                        result: result,
                        useSeverity: false,
                        isExpanded: false,
                        onToggle: {}
                    )
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private func doneRows(_ summary: SecurityAuditSummary) -> some View {
        VStack(spacing: 0) {
            ForEach(summary.scoredResults) { result in
                CheckRow(
                    result: result,
                    useSeverity: true,
                    isExpanded: expandedRowID == result.id,
                    onToggle: {
                        withAnimation(.easeOut(duration: 0.15)) {
                            expandedRowID = expandedRowID == result.id ? nil : result.id
                        }
                    }
                )
            }
        }
    }

    private var pendingState: some View {
        VStack(alignment: .leading, spacing: 13) {
            dashedLine(widthFraction: 0.92)
            dashedLine(widthFraction: 0.78)
            dashedLine(widthFraction: 0.86)
            Text(String(localized: L.Dashboard.resultsAfterScan))
                .opsekFont(.mono)
                .foregroundStyle(OpsekColors.t45)
                .padding(.top, OpsekSpacing.xs)
        }
        .padding(.horizontal, 16 * uiScale)
        // Vertically centered inside the fixed viewport, like the prototype.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func dashedLine(widthFraction: CGFloat) -> some View {
        GeometryReader { proxy in
            Path { path in
                path.move(to: CGPoint(x: 0, y: 9.5))
                path.addLine(to: CGPoint(x: proxy.size.width * widthFraction, y: 9.5))
            }
            .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            .foregroundStyle(OpsekColors.line16)
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }

    private var footerRow: some View {
        HStack(spacing: OpsekSpacing.md) {
            if isAuditing {
                runGroup
            }
            Spacer()
            if !isAuditing {
                if let summary, !summary.isEmpty, findingsCount == 0 {
                    allPassedChip(summary)
                } else {
                    PrimaryButton(fixButtonTitle) {
                        onFixFindings()
                    }
                    .disabled(fixDisabled)
                }
            }
        }
        // Constant footer height across states: the run cluster and the
        // all-clear pill center inside the same 38pt band the button uses,
        // so the card never changes height when the scan starts or ends.
        .frame(height: 38 * uiScale)
        .padding(.horizontal, 16 * uiScale)
        .padding(.vertical, 12 * uiScale)
        .overlay(alignment: .top) {
            Rectangle().fill(OpsekColors.line07).frame(height: 1)
        }
    }

    private var runGroup: some View {
        HStack(spacing: 9) {
            ScanSpinner()
            Text(String(localized: L.Dashboard.scanInProgress))
                .opsekFont(.labelSmall)
                .foregroundStyle(OpsekColors.textPrimary)
            Text(String(
                format: String(localized: L.Dashboard.footerRun),
                locale: .current,
                scanPercent,
                liveResults.count,
                max(expectedCheckCount, liveResults.count)
            ))
                .opsekFont(.mono)
                .foregroundStyle(OpsekColors.t55)
        }
    }

    /// Green all-clear pill after a clean scan. The handoff tracking is .12em,
    /// so 1.2pt at size 10.
    private func allPassedChip(_ summary: SecurityAuditSummary) -> some View {
        HStack(spacing: OpsekSpacing.sm) {
            Image(systemName: "checkmark.circle")
                .opsekFont(allPassIconFont)
                .accessibilityHidden(true)
            Text(String(
                format: String(localized: L.Dashboard.allPassed),
                locale: .current,
                summary.scoredCount
            ))
                .opsekFont(allPassFont)
                .tracking(1.2)
                .textCase(.uppercase)
        }
        .foregroundStyle(OpsekColors.success)
        .padding(.horizontal, 13)
        .padding(.vertical, 6)
        .background(Capsule().fill(OpsekColors.success.opacity(0.1)))
    }

    /// Run line along the card's bottom edge. Its width follows the scan
    /// progress. The `.animation` on the card in `body` animates it.
    @ViewBuilder
    private var scanProgressLine: some View {
        if isAuditing {
            GeometryReader { proxy in
                Rectangle()
                    .fill(OpsekColors.accent)
                    .frame(width: proxy.size.width * scanProgress, height: 2 * uiScale)
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .bottomLeading)
            }
        }
    }

    private var scanProgress: Double {
        let expected = max(expectedCheckCount, liveResults.count, 1)
        return min(Double(liveResults.count) / Double(expected), 1)
    }

    private var scanPercent: Int {
        min(Int(scanProgress * 100), 99)
    }

    // MARK: - Copy

    private var fixButtonTitle: String {
        guard !isAuditing, findingsCount > 0 else {
            return String(localized: L.Dashboard.fixFindings)
        }
        if findingsCount == 1 {
            return String(localized: L.Dashboard.fixOneFinding)
        }
        return String(
            format: String(localized: L.Dashboard.fixNFindings),
            locale: .current,
            findingsCount
        )
    }

    private var fixDisabled: Bool {
        isAuditing || summary == nil || summary?.isEmpty == true || findingsCount == 0
    }
}

// MARK: - Row

private struct CheckRow: View {
    let result: SecurityCheckResult
    /// Done rows show the severity chip. Live rows show only PASS or FAIL.
    let useSeverity: Bool
    let isExpanded: Bool
    let onToggle: () -> Void

    @State private var isHovering = false
    @Environment(\.opsekUIScale) private var uiScale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onToggle) {
                HStack(spacing: OpsekSpacing.md) {
                    Text(CheckTitleCatalog.title(for: result.message))
                        .opsekFont(.labelSmall)
                        .foregroundStyle(OpsekColors.textPrimary)
                        .lineLimit(isExpanded ? nil : 1)
                        .frame(width: 218 * uiScale, alignment: .leading)
                    Text(locationText)
                        .opsekFont(.monoSmall)
                        .foregroundStyle(OpsekColors.t45)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(categoryText)
                        .opsekFont(.monoSmall)
                        .foregroundStyle(OpsekColors.t45)
                        .tracking(0.8)
                        .textCase(.uppercase)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    importancePill
                }
                .padding(.horizontal, 16 * uiScale)
                .frame(height: 36 * uiScale)
                .background(isHovering ? OpsekColors.surface : Color.clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)
            .onHover { isHovering = $0 }
            .help(remediation == nil ? "" : String(localized: L.Dashboard.showHowToFix))
            .accessibilityLabel(Text("\(CheckTitleCatalog.title(for: result.message)), \(categoryText), \(chipText)"))
            .accessibilityHint(Text(remediation == nil ? "" : String(localized: L.Dashboard.expandsRemediation)))

            if isExpanded, let remediation {
                remediationView(remediation)
            }
        }
        // Every row carries its own top hairline (handoff border-top), so
        // the first row doubles as the separator under the header.
        .overlay(alignment: .top) {
            Rectangle().fill(OpsekColors.line07).frame(height: 1)
        }
        .animation(.easeOut(duration: 0.15), value: isHovering)
    }

    private var remediation: CheckRemediation? {
        guard useSeverity, result.level != .success else { return nil }
        return CheckRemediationCatalog.remediation(for: result.message)
    }

    private func remediationView(_ remediation: CheckRemediation) -> some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
            Text(remediation.detail)
                .opsekFont(.caption)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if let urlString = remediation.url, let url = URL(string: urlString) {
                Link(destination: url) {
                    HStack(spacing: OpsekSpacing.xxs) {
                        Image(systemName: "arrow.up.right.square")
                            .accessibilityHidden(true)
                        Text(String(localized: L.Dashboard.appleInstructions))
                    }
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.accent)
                }
            }
            if remediation.requiresRestart {
                Text(String(localized: L.Dashboard.requiresRestart))
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.textMuted)
            }
        }
        .padding(.horizontal, OpsekSpacing.lg)
        .padding(.bottom, OpsekSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OpsekColors.surface)
    }

    /// The Importance pill spans the full 96pt column, like the prototype:
    /// every badge has the same width regardless of its text. The handoff
    /// tracking is .1em, so 0.9pt at size 9.
    private var importancePill: some View {
        Text(chipText)
            .opsekFont(importancePillFont)
            .textCase(.uppercase)
            .tracking(0.9)
            .lineLimit(1)
            .padding(.vertical, 3)
            .frame(width: 96 * uiScale)
            .background(Capsule().fill(pillBackground))
            .foregroundStyle(pillForeground)
    }

    /// Handoff severity ladder. Live rows are binary: PASS in green, FAIL in
    /// the warning tone on an accent wash. Finished rows map criticality to
    /// CRITICAL, HIGH, MEDIUM, and LOW.
    private var pillForeground: Color {
        if result.level == .success { return OpsekColors.success }
        guard useSeverity else { return OpsekColors.warning }
        switch result.criticality {
        case .critical: return OpsekColors.criticalFg
        case .important: return OpsekColors.danger
        case .cosmetic: return OpsekColors.low
        case .unknown: return OpsekColors.amber2
        }
    }

    private var pillBackground: Color {
        if result.level == .success { return OpsekColors.success.opacity(0.12) }
        guard useSeverity else { return OpsekColors.accent.opacity(0.2) }
        switch result.criticality {
        case .critical: return OpsekColors.criticalFg.opacity(0.15)
        case .important: return OpsekColors.danger.opacity(0.1)
        case .cosmetic: return OpsekColors.low.opacity(0.12)
        // The handoff's MEDIUM wash is the literal amber rgba(245,193,66,.26),
        // constant across themes.
        case .unknown: return Color(red: 245 / 255, green: 193 / 255, blue: 66 / 255).opacity(0.26)
        }
    }

    private var locationText: String {
        CheckLocationCatalog.location(for: result.message) ?? ""
    }

    private var categoryText: String {
        localizedCategoryName(result.category)
    }

    private var chipText: String {
        if result.level == .success { return String(localized: L.Dashboard.Pill.pass) }
        guard useSeverity else { return String(localized: L.Dashboard.Pill.fail) }
        switch result.criticality {
        case .critical: return String(localized: L.Dashboard.Pill.critical)
        case .important: return String(localized: L.Dashboard.Pill.high)
        case .cosmetic: return String(localized: L.Dashboard.Pill.low)
        case .unknown: return String(localized: L.Dashboard.Pill.medium)
        }
    }
}

private func localizedCategoryName(_ group: ModuleGroup?) -> String {
    switch group {
    case .system: return String(localized: L.Dashboard.Category.system)
    case .security: return String(localized: L.Dashboard.Category.security)
    case .network: return String(localized: L.Dashboard.Category.network)
    case .privacy: return String(localized: L.Dashboard.Category.privacy)
    case .none: return String(localized: L.Dashboard.Category.general)
    }
}

/// Accent spinner (handoff `opkSpin`). It stays static under Reduce Motion.
private struct ScanSpinner: View {
    @State private var spinning = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.opsekUIScale) private var uiScale

    var body: some View {
        Circle()
            .stroke(OpsekColors.accent.opacity(0.25), lineWidth: 2 * uiScale)
            .overlay(
                Circle()
                    .trim(from: 0, to: 0.22)
                    .stroke(
                        OpsekColors.accent,
                        style: StrokeStyle(lineWidth: 2 * uiScale, lineCap: .round)
                    )
                    .rotationEffect(.degrees(spinning ? 360 : 0))
                    .animation(
                        reduceMotion ? nil : .linear(duration: 0.8).repeatForever(autoreverses: false),
                        value: spinning
                    )
            )
            .frame(width: 14 * uiScale, height: 14 * uiScale)
            .onAppear { spinning = true }
    }
}

#if canImport(PreviewsMacros)
#Preview("Done") {
    AuditResultsTable(
        summary: SecurityAuditSummary(results: [
            .init(level: .success, message: "Gatekeeper enabled", criticality: .critical, category: .security),
            .init(level: .error, message: "FileVault is disabled", criticality: .critical, category: .security),
            .init(level: .error, message: "Firewall is disabled", criticality: .critical, category: .network),
            .init(level: .warning, message: "Bluetooth advertising still on", criticality: .important, category: .network)
        ]),
        liveResults: [],
        isAuditing: false,
        expectedCheckCount: 20,
        onFixFindings: {}
    )
    .frame(width: 780)
    .padding()
    .background(OpsekColors.background)
}

#Preview("Scanning") {
    AuditResultsTable(
        summary: nil,
        liveResults: [
            .init(level: .success, message: "Gatekeeper enabled", category: .security),
            .init(level: .error, message: "FileVault is disabled", category: .security),
            .init(level: .success, message: "Firewall enabled", category: .network)
        ],
        isAuditing: true,
        expectedCheckCount: 20,
        onFixFindings: {}
    )
    .frame(width: 780)
    .padding()
    .background(OpsekColors.background)
}

#Preview("Idle") {
    AuditResultsTable(summary: nil, liveResults: [], isAuditing: false, expectedCheckCount: 20, onFixFindings: {})
        .frame(width: 780)
        .padding()
        .background(OpsekColors.background)
}
#endif
