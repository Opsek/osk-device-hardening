import SwiftUI
import Domain
import DesignSystem

/// Bottom card of the status board, matching the prototype's table:
/// Check | Location | Category | Importance. While a scan runs it shows a
/// rolling feed of the last few rows with PASS / FAIL chips; once done it
/// lists every scored check with its severity chip. Clicking a row still
/// expands its remediation inline (catalog-driven).
///
/// The footer carries the single "what next" affordance: the primary
/// "Fix N findings" button that hands the failing modules to the Modules
/// screen, or the green "All N checks passed" pill after a clean scan.
struct AuditResultsTable: View {
    let summary: SecurityAuditSummary?
    /// Rows received so far by the in-flight scan.
    let liveResults: [SecurityCheckResult]
    let isAuditing: Bool
    let onFixFindings: () -> Void

    @State private var expandedRowID: UUID?
    @Environment(\.opsekUIScale) private var uiScale

    /// How many trailing rows the live feed keeps on screen.
    private static let liveFeedLength = 7

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerRow
            Divider().overlay(OpsekColors.divider)
            bodyViewport
            Divider().overlay(OpsekColors.divider)
            footerRow
        }
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous))
    }

    private var findingsCount: Int {
        guard let summary else { return 0 }
        return summary.results.filter { $0.level == .error || $0.level == .warning }.count
    }

    // MARK: - Sections

    private var headerRow: some View {
        HStack(spacing: OpsekSpacing.md) {
            Text("Check").frame(width: 218 * uiScale, alignment: .leading)
            Text("Location").frame(maxWidth: .infinity, alignment: .leading)
            Text("Category").frame(width: 150 * uiScale, alignment: .leading)
            Text("Importance").frame(width: 96 * uiScale, alignment: .center)
        }
        .kicker()
        .foregroundStyle(OpsekColors.textMuted)
        .padding(.horizontal, OpsekSpacing.lg)
        .padding(.vertical, OpsekSpacing.md)
    }

    /// Fixed-height results area, like the prototype's 245px viewport: the
    /// card never grows or shrinks. Idle shows the dashed placeholder, the
    /// scan feeds the newest rows, and the finished list scrolls inside.
    private var bodyViewport: some View {
        Group {
            if isAuditing {
                if liveResults.isEmpty {
                    // The prototype leaves the viewport blank while the
                    // first rows are still on their way.
                    Color.clear
                } else {
                    liveRows
                        .frame(maxHeight: .infinity, alignment: .top)
                }
            } else if let summary, !summary.isEmpty {
                ScrollView(.vertical) {
                    doneRows(summary)
                }
            } else {
                pendingState(message: "Results appear after the scan.")
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 245 * uiScale)
        .clipped()
    }

    /// Rolling feed while the scan runs: the newest rows, binary PASS / FAIL.
    private var liveRows: some View {
        VStack(spacing: 0) {
            ForEach(liveResults.suffix(Self.liveFeedLength)) { result in
                CheckRow(
                    result: result,
                    useSeverity: false,
                    isExpanded: false,
                    onToggle: {}
                )
                Divider().overlay(OpsekColors.divider)
            }
        }
    }

    /// Every scored check of the finished audit, severity chips on findings.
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
                if result.id != summary.scoredResults.last?.id {
                    Divider().overlay(OpsekColors.divider)
                }
            }
        }
    }

    private func pendingState(message: String) -> some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.md) {
            dashedLine(widthFraction: 0.92)
            dashedLine(widthFraction: 0.78)
            dashedLine(widthFraction: 0.86)
            Text(message)
                .opsekFont(.monoSmall)
                .foregroundStyle(OpsekColors.textMuted)
                .padding(.top, OpsekSpacing.xs)
        }
        .padding(OpsekSpacing.lg)
        // Vertically centered inside the fixed viewport, like the prototype.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func dashedLine(widthFraction: CGFloat) -> some View {
        GeometryReader { proxy in
            Path { path in
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: proxy.size.width * widthFraction, y: 0))
            }
            .stroke(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            .foregroundStyle(OpsekColors.border)
        }
        .frame(height: 1)
        .accessibilityHidden(true)
    }

    /// Right-aligned action: Fix button before/after a scan with findings,
    /// the green all-clear pill after a clean one.
    private var footerRow: some View {
        HStack(spacing: OpsekSpacing.md) {
            Spacer()
            if let summary, !summary.isEmpty, !isAuditing, findingsCount == 0 {
                HStack(spacing: OpsekSpacing.xs) {
                    Image(systemName: "checkmark.circle")
                        .opsekFont(.iconCaption)
                        .accessibilityHidden(true)
                    Text("All \(summary.scoredCount) checks passed")
                        .opsekFont(.monoSmall)
                }
                .foregroundStyle(OpsekColors.success)
                .padding(.horizontal, OpsekSpacing.md)
                .padding(.vertical, OpsekSpacing.xs)
                .background(Capsule().fill(OpsekColors.success.opacity(0.1)))
            } else {
                PrimaryButton(fixButtonTitle) {
                    onFixFindings()
                }
                .disabled(fixDisabled)
            }
        }
        .padding(.horizontal, OpsekSpacing.lg)
        .padding(.vertical, OpsekSpacing.md)
    }

    // MARK: - Copy

    private var fixButtonTitle: String {
        guard !isAuditing, findingsCount > 0 else { return "Fix findings" }
        return "Fix \(findingsCount) finding\(findingsCount == 1 ? "" : "s")"
    }

    private var fixDisabled: Bool {
        isAuditing || summary == nil || summary?.isEmpty == true || findingsCount == 0
    }
}

// MARK: - Row

private struct CheckRow: View {
    let result: SecurityCheckResult
    /// Done rows show the severity chip; live rows stay binary PASS / FAIL.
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
                        .opsekFont(.labelMedium)
                        .foregroundStyle(OpsekColors.textPrimary)
                        .lineLimit(isExpanded ? nil : 1)
                        .frame(width: 218 * uiScale, alignment: .leading)
                    Text(locationText)
                        .opsekFont(.monoSmall)
                        .foregroundStyle(OpsekColors.textMuted)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(categoryText)
                        .opsekFont(.monoSmall)
                        .foregroundStyle(OpsekColors.textMuted)
                        .textCase(.uppercase)
                        .lineLimit(1)
                        .frame(width: 150 * uiScale, alignment: .leading)
                    importancePill
                }
                .padding(.horizontal, OpsekSpacing.lg)
                .padding(.vertical, OpsekSpacing.md - 2)
                .background(isHovering ? OpsekColors.surface : Color.clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isHovering = $0 }
            .help(remediation == nil ? "" : "Show how to fix")
            .accessibilityLabel(Text("\(CheckTitleCatalog.title(for: result.message)), \(categoryText), \(chipText)"))
            .accessibilityHint(Text(remediation == nil ? "" : "Expands remediation"))

            if isExpanded, let remediation {
                remediationView(remediation)
            }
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
                        Text("Apple instructions")
                    }
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.accent)
                }
            }
            if remediation.requiresRestart {
                Text("Takes effect after you restart your Mac.")
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.textMuted)
            }
        }
        .padding(.horizontal, OpsekSpacing.lg)
        .padding(.bottom, OpsekSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OpsekColors.surface)
    }

    /// The Importance column pill spans the full 96pt column, like the
    /// prototype: every badge has the same width regardless of its text.
    private var importancePill: some View {
        Text(chipText)
            .opsekFont(.monoSmall)
            .textCase(.uppercase)
            .tracking(0.8)
            .lineLimit(1)
            .padding(.vertical, OpsekSpacing.xxs + 1)
            .frame(width: 96 * uiScale)
            .background(Capsule().fill(pillBackground))
            .foregroundStyle(pillForeground)
    }

    /// LOW severity is the calm blue info tint in the prototype, so it
    /// gets its own branch instead of the neutral grey.
    private var isLowSeverity: Bool {
        useSeverity && result.level != .success && result.criticality == .cosmetic
    }

    private var pillForeground: Color {
        if isLowSeverity { return OpsekColors.info }
        switch chipLevel {
        case .success: return OpsekColors.success
        case .warning: return OpsekColors.warning
        case .danger: return OpsekColors.danger
        case .neutral: return OpsekColors.textSecondary
        }
    }

    private var pillBackground: Color {
        if isLowSeverity { return OpsekColors.info.opacity(0.12) }
        switch chipLevel {
        case .success: return OpsekColors.success.opacity(0.12)
        case .warning: return OpsekColors.warning.opacity(0.12)
        case .danger: return OpsekColors.danger.opacity(0.14)
        case .neutral: return OpsekColors.surfaceOverlay
        }
    }

    private var locationText: String {
        CheckLocationCatalog.location(for: result.message) ?? ""
    }

    private var categoryText: String {
        result.category?.displayName ?? "General"
    }

    /// Importance chip. Passes stay green; findings map their criticality to
    /// the prototype's severity ladder.
    private var chipText: String {
        if result.level == .success { return "Pass" }
        guard useSeverity else { return "Fail" }
        switch result.criticality {
        case .critical: return "Critical"
        case .important: return "High"
        case .cosmetic: return "Low"
        case .unknown: return "Medium"
        }
    }

    private var chipLevel: StatusBadge.Level {
        if result.level == .success { return .success }
        guard useSeverity else { return .warning }
        switch result.criticality {
        case .critical: return .danger
        case .important: return .danger
        case .cosmetic: return .neutral
        case .unknown: return .warning
        }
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
        onFixFindings: {}
    )
    .frame(width: 780)
    .padding()
    .background(OpsekColors.background)
}

#Preview("Idle") {
    AuditResultsTable(summary: nil, liveResults: [], isAuditing: false, onFixFindings: {})
        .frame(width: 780)
        .padding()
        .background(OpsekColors.background)
}
#endif
