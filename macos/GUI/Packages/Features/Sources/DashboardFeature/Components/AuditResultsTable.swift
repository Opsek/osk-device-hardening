import SwiftUI
import Domain
import DesignSystem
import Localization
import SharedFeatureUI

private enum CheckColumns {
    static let titleMinimum: CGFloat = 218
    static let disclosureWidth = OpsekSpacing.md + OpsekSpacing.xs
    static let importanceWidth: CGFloat = 108
}

/// Bottom card of the status board, with the columns Check, Location,
/// Category, and Importance. While a scan runs, the card shows a rolling
/// feed of the last few rows with PASS and FAIL chips. After the scan, it
/// lists notices and scored checks. Each row opens an explanation and,
/// for findings, a suggested action.
///
/// The footer shows one next step at a time. During the scan, a spinner and
/// a progress caption sit on the left, and an accent line grows along the
/// card's bottom edge. After the scan, the "Review fixes" button hands the
/// failing modules to the Modules screen, or the green "All N checks passed"
/// pill appears after a clean scan.
struct AuditResultsTable: View {
    let review: DashboardReview
    /// Rows received so far by the in-flight scan.
    let liveResults: [SecurityCheckResult]
    let isAuditing: Bool
    /// Estimated scored-check total for the running scan. It drives the
    /// footer percent and the progress line.
    let expectedCheckCount: Int
    let onFixFindings: () -> Void

    @State private var expandedRowID: UUID?
    @State private var resultsWidth: CGFloat?
    @Environment(\.opsekUIScale) private var uiScale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !isAuditing && review.visibleRows.isEmpty {
                emptyState
            } else {
                headerRow
                bodyViewport
                footerRow
            }
        }
        // Keep the entire progress line inside the panel's one-point outline.
        .overlay(alignment: .bottomLeading) { scanProgressLine.padding(.bottom, 1) }
        .opsekPanel()
    }

    // MARK: - Sections

    /// Match the visible row width, including when AppKit hides the scroller.
    private var headerRow: some View {
        HStack(spacing: OpsekSpacing.md) {
            Text(String(localized: L.Dashboard.tableCheck))
                .padding(.leading, isAuditing ? 0 : CheckColumns.disclosureWidth * uiScale)
                .frame(minWidth: CheckColumns.titleMinimum * uiScale, maxWidth: .infinity, alignment: .leading)
            Text(String(localized: L.Dashboard.tableLocation)).frame(maxWidth: .infinity, alignment: .leading)
            Text(String(localized: L.Dashboard.tableCategory)).frame(maxWidth: .infinity, alignment: .leading)
            Text(String(localized: L.Dashboard.tableImportance)).frame(width: CheckColumns.importanceWidth * uiScale, alignment: .center)
        }
        .opsekFont(.labelMedium)
        .foregroundStyle(OpsekColors.textPrimary)
        .accessibilityAddTraits(.isHeader)
        .padding(.horizontal, 16 * uiScale)
        .frame(maxWidth: isAuditing ? nil : resultsWidth, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 36 * uiScale)
        .background(OpsekColors.card2)
    }

    /// Results area that fills the height the card gets. The board has a
    /// fixed layout, so that height is the window height left after the hero
    /// band, the same in every state. The minimum height guards only the
    /// smallest windows. The finished list scrolls inside.
    private var bodyViewport: some View {
        Group {
            if isAuditing {
                if liveResults.isEmpty {
                    ProgressView(String(localized: L.Dashboard.startingChecks))
                        .controlSize(.small)
                } else {
                    liveRows
                }
            } else {
                CompletedChecks(rows: review.visibleRows, expandedRowID: $expandedRowID) {
                    resultsWidth = $0
                }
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

    private var emptyState: some View {
        VStack(spacing: OpsekSpacing.sm) {
            Image(systemName: "checklist")
                .font(.system(size: 24 * uiScale, weight: .medium))
                .foregroundStyle(OpsekColors.accent)
                .accessibilityHidden(true)
            Text(review.summary == nil ? L.Dashboard.resultsAfterScan : L.Dashboard.Chip.noChecks)
                .opsekFont(.titleSmall)
                .foregroundStyle(OpsekColors.textPrimary)
            Text(review.summary == nil ? L.Dashboard.scanHint : L.Dashboard.noResultsHint)
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.t65)
                .frame(maxWidth: 410 * uiScale)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, OpsekSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var footerRow: some View {
        HStack(spacing: OpsekSpacing.md) {
            if isAuditing {
                runGroup
            } else {
                if review.isStale {
                    footerHint(String(localized: L.Dashboard.rescanHint))
                } else if let summary = review.summary, review.allPassed {
                    allPassedChip(summary)
                } else if review.findingsCount == 0 && !review.notices.isEmpty {
                    footerHint(String(localized: L.Dashboard.reviewInfo))
                } else {
                    if review.manualCount > 0 {
                        footerHint(String(format: String(localized: L.Dashboard.manualHint),
                                          locale: .current, review.manualCount))
                    }
                    Spacer(minLength: 0)
                    if review.fixableCount > 0 {
                        OpsekButton(.tinted, fixButtonTitle, systemImage: "checklist", size: .sm, action: onFixFindings)
                            .fixedSize()
                            .disabled(review.fixIDs.isEmpty)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: OpsekButtonSize.sm.height * uiScale)
        .padding(.horizontal, 16 * uiScale)
        .padding(.vertical, 12 * uiScale)
        .overlay(alignment: .top) {
            Rectangle().fill(OpsekColors.divider).frame(height: 1)
        }
    }

    private func footerHint(_ message: String) -> some View {
        Text(message)
            .opsekFont(.bodyEmphasis)
            .foregroundStyle(OpsekColors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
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
                .foregroundStyle(OpsekColors.t65)
        }
    }

    private func allPassedChip(_ summary: SecurityAuditSummary) -> some View {
        HStack(spacing: OpsekSpacing.sm) {
            Image(systemName: "checkmark.circle")
                .opsekFont(.iconSmall)
                .accessibilityHidden(true)
            Text(String(
                format: String(localized: L.Dashboard.allPassed),
                locale: .current,
                summary.scoredCount
            ))
        }
        .opsekStatusLabel(foreground: OpsekColors.success, background: OpsekColors.success.opacity(0.1))
    }

    /// Animate only the line. Moving live rows overlap during rapid updates.
    @ViewBuilder
    private var scanProgressLine: some View {
        if isAuditing {
            GeometryReader { proxy in
                Rectangle()
                    .fill(OpsekColors.accent)
                    .frame(width: proxy.size.width * scanProgress, height: 2 * uiScale)
                    .animation(.linear(duration: 0.2), value: scanProgress)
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
        review.fixableCount == 1
            ? String(localized: L.Dashboard.fixOneFinding)
            : String(format: String(localized: L.Dashboard.fixNFindings), locale: .current, review.fixableCount)
    }
}

struct CompletedChecks: View {
    let rows: [SecurityCheckResult]
    @Binding var expandedRowID: UUID?
    let onWidthChange: (CGFloat) -> Void

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.vertical) {
                VStack(spacing: 0) {
                    ForEach(rows) { result in
                        CheckRow(result: result, useSeverity: true, isExpanded: expandedRowID == result.id) {
                            expandedRowID = expandedRowID == result.id ? nil : result.id
                        }
                        .id(result.id)
                    }
                }
                .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: onWidthChange)
                .opsekScrollIndicators()
            }
            .onChange(of: expandedRowID) { id in
                // Only scroll as far as needed to reveal the expanded row.
                if let id { reader.scrollTo(id) }
            }
        }
    }
}

// MARK: - Row

struct CheckRow: View {
    let result: SecurityCheckResult
    /// Done rows show the severity chip. Live rows show only PASS or FAIL.
    let useSeverity: Bool
    let isExpanded: Bool
    let onToggle: () -> Void

    @State private var isHovering = false
    @Environment(\.opsekUIScale) private var uiScale

    var body: some View {
        let details = CheckDetails(result)
        let hint = String(localized: isExpanded ? L.Dashboard.hideDetails : L.Dashboard.showDetails)
        VStack(alignment: .leading, spacing: 0) {
            if useSeverity {
                Button(action: onToggle) {
                    columns(details)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { isHovering = $0 }
                .help(hint)
                .accessibilityLabel(Text([details.title, details.location, categoryText, String(localized: pill.text)]
                    .filter { !$0.isEmpty }.joined(separator: ", ")))
                .accessibilityValue(Text(isExpanded ? L.Common.expanded : L.Common.collapsed))
                .accessibilityHint(Text(hint))
            } else {
                columns(details)
            }

            if isExpanded {
                detailsView(details)
            }
        }
        .background(isExpanded || isHovering ? OpsekColors.surface : Color.clear)
        // Every row carries its own top hairline (handoff border-top), so
        // the first row doubles as the separator under the header.
        .overlay(alignment: .top) {
            Rectangle().fill(OpsekColors.divider).frame(height: 1)
        }
    }

    private func columns(_ details: CheckDetails) -> some View {
        HStack(spacing: OpsekSpacing.md) {
            HStack(spacing: OpsekSpacing.xs * uiScale) {
                if useSeverity {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .opsekFont(.caption)
                        .frame(width: OpsekSpacing.md * uiScale)
                        .foregroundStyle(OpsekColors.t65)
                        .accessibilityHidden(true)
                }
                Text(details.title)
                    .opsekFont(.labelSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .lineLimit(useSeverity ? nil : 1)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(minWidth: CheckColumns.titleMinimum * uiScale, maxWidth: .infinity, alignment: .leading)
            Text(details.location)
                .opsekFont(.caption)
                .foregroundStyle(OpsekColors.t65)
                .lineLimit(useSeverity ? nil : 1)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(categoryText)
                .opsekFont(.caption)
                .foregroundStyle(OpsekColors.textSecondary)
                .lineLimit(useSeverity ? nil : 1)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            importancePill
        }
        .padding(.horizontal, 16 * uiScale)
        .padding(.vertical, useSeverity ? 6 * uiScale : 0)
        .frame(minHeight: 36 * uiScale)
    }

    private func detailsView(_ details: CheckDetails) -> some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm * uiScale) {
            Text(details.explanation)
                .opsekFont(.caption)
                .foregroundStyle(OpsekColors.t65)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            if let action = details.action {
                Text(action)
                    .opsekFont(.labelSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            if let url = details.supportURL {
                Link(destination: url) {
                    HStack(spacing: OpsekSpacing.xxs) {
                        Image(systemName: "arrow.up.right.square")
                            .accessibilityHidden(true)
                        Text(String(localized: L.Dashboard.appleInstructions))
                    }
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.warning)
                }
            }
        }
        .lineSpacing(2 * uiScale)
        .frame(maxWidth: 680 * uiScale, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Match the label inset, including the fixed chevron slot and its gap.
        .padding(.leading, (OpsekSpacing.lg + CheckColumns.disclosureWidth) * uiScale)
        .padding(.trailing, OpsekSpacing.lg * uiScale)
        .padding(.top, OpsekSpacing.sm * uiScale)
        .padding(.bottom, OpsekSpacing.lg * uiScale)
    }

    private var importancePill: some View {
        Text(pill.text)
            .minimumScaleFactor(0.85)
            .opsekStatusLabel(foreground: pill.foreground, background: pill.background)
            .frame(width: CheckColumns.importanceWidth * uiScale)
    }

    /// Handoff severity ladder. Live rows are binary: PASS in green, FAIL in
    /// the warning tone on an accent wash. Finished rows map criticality to
    /// CRITICAL, HIGH, MEDIUM, and LOW.
    private var pill: (text: LocalizedStringResource, foreground: Color, background: Color) {
        typealias P = L.Dashboard.Pill
        typealias C = OpsekColors
        if result.level == .info { return (P.info, C.textPrimary, C.line07) }
        if result.level == .success { return (P.pass, C.success, C.success.opacity(0.12)) }
        guard useSeverity else { return (P.fail, C.warning, C.accent.opacity(0.10)) }
        switch result.criticality {
        case .critical: return (P.critical, C.criticalFg, C.criticalFg.opacity(0.15))
        case .important: return (P.high, C.danger, C.danger.opacity(0.1))
        case .cosmetic: return (P.low, C.low, C.lowWash)
        case .unknown: return (P.medium, C.amber2, C.mediumWash)
        }
    }

    private var categoryText: String {
        String(localized: result.category?.title ?? L.Dashboard.Category.general)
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
        review: DashboardReview(summary: SecurityAuditSummary(results: [
            .init(level: .success, message: "Gatekeeper enabled", criticality: .critical, category: .security),
            .init(level: .error, message: "FileVault is disabled", criticality: .critical, category: .security),
            .init(level: .error, message: "Firewall is disabled", criticality: .critical, category: .network),
            .init(level: .warning, message: "Bluetooth advertising still on", criticality: .important, category: .network)
        ])),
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
        review: DashboardReview(summary: nil),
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
    AuditResultsTable(review: DashboardReview(summary: nil), liveResults: [], isAuditing: false, expectedCheckCount: 20, onFixFindings: {})
        .frame(width: 780)
        .padding()
        .background(OpsekColors.background)
}
#endif
