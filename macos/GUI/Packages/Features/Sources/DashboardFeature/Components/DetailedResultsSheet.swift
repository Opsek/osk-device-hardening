import SwiftUI
import Domain
import DesignSystem

/// Drill-down sheet presenting the individual check results filtered by
/// level. Triggered from the Dashboard's status tiles so a user can answer
/// "what's the one warning?" or "which checks actually passed?" without
/// leaving the Dashboard or hunting through the log file.
struct DetailedResultsSheet: View {
    let level: SecurityCheckLevel
    let results: [SecurityCheckResult]
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider().background(OpsekColors.divider)
            if filtered.isEmpty {
                emptyState
            } else {
                resultsList
            }
        }
        .frame(minWidth: 520, idealWidth: 640, minHeight: 360, idealHeight: 480)
        .background(OpsekColors.background)
    }

    private var filtered: [SecurityCheckResult] {
        results.filter { $0.level == level }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.md) {
            Image(systemName: levelIcon)
                .font(.title2)
                .foregroundStyle(levelColor)
                .accessibilityLabel(Text(levelWord))
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text(headerTitle)
                    .font(OpsekTypography.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                Text(headerSubtitle)
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textSecondary)
            }
            Spacer()
            Button("Close", action: onDismiss)
                .keyboardShortcut(.cancelAction)
        }
        .padding(OpsekSpacing.xl)
    }

    private var resultsList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
                ForEach(filtered) { result in
                    HStack(alignment: .top, spacing: OpsekSpacing.md) {
                        Image(systemName: levelIcon)
                            .font(.body)
                            .foregroundStyle(levelColor)
                            .padding(.top, 2)
                            .accessibilityLabel(Text(levelWord))
                        VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                            Text(result.message)
                                .font(OpsekTypography.bodyMedium)
                                .foregroundStyle(OpsekColors.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                            if let remediation = remediation(for: result) {
                                remediationView(remediation)
                            }
                        }
                    }
                    .padding(OpsekSpacing.md)
                    .background(
                        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                            .fill(OpsekColors.surface)
                    )
                }
            }
            .padding(OpsekSpacing.xl)
        }
    }

    private var emptyState: some View {
        VStack(spacing: OpsekSpacing.sm) {
            Image(systemName: "checkmark.circle")
                .font(.title)
                .foregroundStyle(OpsekColors.textMuted)
                .accessibilityHidden(true)
            Text("Nothing in this category.")
                .font(OpsekTypography.bodyMedium)
                .foregroundStyle(OpsekColors.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Remediation is only meaningful for things that are not already in a
    /// good state, so we never attach it to a passed check (whose message can
    /// still match a catalog fragment, e.g. "FileVault is enabled").
    private func remediation(for result: SecurityCheckResult) -> CheckRemediation? {
        guard result.level != .success else { return nil }
        return CheckRemediationCatalog.remediation(for: result.message)
    }

    @ViewBuilder
    private func remediationView(_ remediation: CheckRemediation) -> some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
            Text(remediation.detail)
                .font(OpsekTypography.caption)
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
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.accent)
                }
            }

            if remediation.requiresRestart {
                HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.xxs) {
                    Image(systemName: "arrow.clockwise.circle")
                        .accessibilityHidden(true)
                    Text("Takes effect after you restart your Mac.")
                }
                .font(OpsekTypography.caption)
                .foregroundStyle(OpsekColors.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var headerTitle: String {
        switch level {
        case .success: return "Passed checks"
        case .warning: return "Warnings"
        case .error:   return "Failed checks"
        case .info:    return "Notes"
        }
    }

    private var headerSubtitle: String {
        let count = filtered.count
        switch level {
        case .success: return "\(count) check\(count == 1 ? "" : "s") your Mac is configured correctly for."
        case .warning: return "\(count) item\(count == 1 ? "" : "s") to review. Not critical, but worth knowing."
        case .error:   return "\(count) check\(count == 1 ? "" : "s") that need attention."
        case .info:    return "\(count) informational note\(count == 1 ? "" : "s")."
        }
    }

    private var levelIcon: String {
        switch level {
        case .success: return "checkmark.shield.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error:   return "xmark.shield.fill"
        case .info:    return "info.circle.fill"
        }
    }

    /// Spoken word for the level glyph. Pass / Warn / Fail are otherwise
    /// conveyed by color alone, which VoiceOver cannot announce.
    private var levelWord: String {
        switch level {
        case .success: return "Passed"
        case .warning: return "Warning"
        case .error:   return "Failed"
        case .info:    return "Information"
        }
    }

    private var levelColor: Color {
        switch level {
        case .success: return OpsekColors.success
        case .warning: return OpsekColors.warning
        case .error:   return OpsekColors.danger
        case .info:    return OpsekColors.accent
        }
    }
}
