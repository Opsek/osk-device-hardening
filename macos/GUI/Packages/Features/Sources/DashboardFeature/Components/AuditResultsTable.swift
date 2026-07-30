import SwiftUI
import Domain
import DesignSystem

/// Bottom card of the status board: the findings that need attention,
/// failures first, as a compact Check / Category / Result table. Clicking a
/// row expands its remediation inline (catalog-driven), so the user never
/// leaves the board to learn how to fix something.
///
/// Passed checks are intentionally absent here; they live behind the
/// "passed" chip on the score card. After a clean audit the table celebrates
/// instead of sitting empty.
struct AuditResultsTable: View {
    let summary: SecurityAuditSummary?
    let isAuditing: Bool

    @State private var expandedRowID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerRow
            Divider().overlay(OpsekColors.divider)

            if let summary, !summary.isEmpty {
                if findings.isEmpty {
                    // Mid-scan an all-successes prefix is not a verdict yet.
                    if isAuditing {
                        pendingState(message: "Checks are running.")
                    } else {
                        allClearState
                    }
                } else {
                    rows
                }
            } else if isAuditing {
                pendingState(message: "Checks are running.")
            } else {
                pendingState(message: "Results appear here after the first scan.")
            }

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

    /// Warnings and errors, errors first, stable by message.
    private var findings: [SecurityCheckResult] {
        guard let summary else { return [] }
        return summary.results
            .filter { $0.level == .error || $0.level == .warning }
            .sorted { lhs, rhs in
                if lhs.level != rhs.level { return lhs.level == .error }
                return lhs.message < rhs.message
            }
    }

    // MARK: - Sections

    private var headerRow: some View {
        HStack(spacing: OpsekSpacing.md) {
            Text("Check").frame(maxWidth: .infinity, alignment: .leading)
            Text("Category").frame(width: 160, alignment: .leading)
            Text("Result").frame(width: 130, alignment: .center)
        }
        .kicker()
        .foregroundStyle(OpsekColors.textMuted)
        .padding(.horizontal, OpsekSpacing.lg)
        .padding(.vertical, OpsekSpacing.md)
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(findings) { result in
                FindingRow(
                    result: result,
                    isExpanded: expandedRowID == result.id,
                    onToggle: {
                        withAnimation(.easeOut(duration: 0.15)) {
                            expandedRowID = expandedRowID == result.id ? nil : result.id
                        }
                    }
                )
                if result.id != findings.last?.id {
                    Divider().overlay(OpsekColors.divider)
                }
            }
        }
    }

    private var allClearState: some View {
        HStack(spacing: OpsekSpacing.sm) {
            Image(systemName: "checkmark.circle")
                .foregroundStyle(OpsekColors.success)
                .accessibilityHidden(true)
            Text("Everything passed. No findings to review.")
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(OpsekSpacing.xl)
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
        .frame(maxWidth: .infinity, alignment: .leading)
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

    private var footerRow: some View {
        HStack(spacing: OpsekSpacing.md) {
            Text(footerText)
                .opsekFont(.monoSmall)
                .foregroundStyle(OpsekColors.textMuted)
            Spacer()
            StatusBadge(tagText, level: tagLevel, compact: true)
        }
        .padding(.horizontal, OpsekSpacing.lg)
        .padding(.vertical, OpsekSpacing.sm)
    }

    // MARK: - Copy

    private var footerText: String {
        if isAuditing { return "Auditing. Nothing is being changed." }
        guard let summary, !summary.isEmpty else { return "Read-only · about 15 s" }
        return "\(summary.successCount) of \(summary.scoredCount) checks passed the OPSEK baseline."
    }

    private var tagText: String {
        if isAuditing { return "Running" }
        guard let summary, !summary.isEmpty else { return "Ready" }
        let count = findings.count
        if count == 0 { return "All clear" }
        return count == 1 ? "1 finding" : "\(count) findings"
    }

    private var tagLevel: StatusBadge.Level {
        if isAuditing { return .neutral }
        guard let summary, !summary.isEmpty else { return .neutral }
        return findings.isEmpty ? .success : .warning
    }
}

// MARK: - Row

private struct FindingRow: View {
    let result: SecurityCheckResult
    let isExpanded: Bool
    let onToggle: () -> Void

    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onToggle) {
                HStack(spacing: OpsekSpacing.md) {
                    Text(result.message)
                        .opsekFont(.labelMedium)
                        .foregroundStyle(OpsekColors.textPrimary)
                        .lineLimit(isExpanded ? nil : 1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(categoryText)
                        .opsekFont(.monoSmall)
                        .foregroundStyle(OpsekColors.textMuted)
                        .frame(width: 160, alignment: .leading)
                    StatusBadge(severityText, level: severityBadge, compact: true)
                        .frame(width: 130, alignment: .center)
                }
                .padding(.horizontal, OpsekSpacing.lg)
                .padding(.vertical, OpsekSpacing.md - 2)
                .background(isHovering ? OpsekColors.surface : Color.clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isHovering = $0 }
            .help(remediation == nil ? "No remediation notes" : "Show how to fix")
            .accessibilityLabel(Text("\(result.message), \(categoryText), \(severityText)"))
            .accessibilityHint(Text(remediation == nil ? "" : "Expands remediation"))

            if isExpanded, let remediation {
                remediationView(remediation)
            }
        }
        .animation(.easeOut(duration: 0.15), value: isHovering)
    }

    private var remediation: CheckRemediation? {
        CheckRemediationCatalog.remediation(for: result.message)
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

    private var categoryText: String {
        result.category?.displayName ?? "General"
    }

    /// Result column shows impact, not the raw level: Critical is the only
    /// red element on the whole board; everything else stays amber or quiet.
    private var severityText: String {
        switch result.criticality {
        case .critical: return "Critical"
        case .important: return "High"
        case .cosmetic: return "Low"
        case .unknown: return result.level == .error ? "Fail" : "Warning"
        }
    }

    private var severityBadge: StatusBadge.Level {
        switch result.criticality {
        case .critical: return .danger
        case .important: return .warning
        case .cosmetic: return .neutral
        case .unknown: return .warning
        }
    }
}

#if canImport(PreviewsMacros)
#Preview("Findings") {
    AuditResultsTable(
        summary: SecurityAuditSummary(results: [
            .init(level: .success, message: "Gatekeeper enabled", criticality: .critical, category: .security),
            .init(level: .error, message: "FileVault is disabled", criticality: .critical, category: .security),
            .init(level: .error, message: "Firewall is disabled", criticality: .critical, category: .network),
            .init(level: .warning, message: "Bluetooth advertising still on", criticality: .important, category: .network)
        ]),
        isAuditing: false
    )
    .frame(width: 720)
    .padding()
    .background(OpsekColors.background)
}

#Preview("Idle") {
    AuditResultsTable(summary: nil, isAuditing: false)
        .frame(width: 720)
        .padding()
        .background(OpsekColors.background)
}
#endif
