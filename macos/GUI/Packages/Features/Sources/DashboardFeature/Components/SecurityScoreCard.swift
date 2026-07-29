import SwiftUI
import Domain
import DesignSystem

/// Left card of the status board. Three states:
///   - idle: "Awaiting first scan" with the hero Run CTA
///   - auditing: progress with the read-only reassurance
///   - done: the big score, verdict, and level chips that drill into details
///
/// The big number replaces the old radial gauge: on a board dense with small
/// mono labels, a 56 pt figure reads faster than a ring and leaves room for
/// the verdict line under it.
struct SecurityScoreCard: View {
    let output: RunSecurityAuditUseCase.Output?
    let isAuditing: Bool
    let isApplying: Bool
    let auditError: String?
    let lastAuditedAt: Date?
    let onRunAudit: () -> Void
    let onSelectLevel: (SecurityCheckLevel) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Security score")
                    .kicker()
                    .foregroundStyle(OpsekColors.textMuted)
                Spacer()
                OpsekMark(size: 20)
            }

            Group {
                if isAuditing {
                    auditingState
                } else if let output {
                    doneState(output)
                } else {
                    idleState
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
                TickStrip(results: output?.summary.scoredResults ?? [])
                Text(tickCaption)
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.textMuted)
            }
        }
        .padding(OpsekSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
    }

    // MARK: - States

    private var idleState: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.md) {
            // titleSmall matches the other card headings ("Hardening
            // actions"); titleMedium made this card shout over the page.
            Text("Awaiting first scan.")
                .opsekFont(.titleSmall)
                .foregroundStyle(OpsekColors.textPrimary)
            Text("Read-only checks across System, Security & Access, Network and Privacy. Nothing is modified.")
                .opsekFont(.caption)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: OpsekSpacing.md) {
                PrimaryButton("Run security check", systemImage: "shield.lefthalf.filled") {
                    onRunAudit()
                }
                .disabled(isAuditing || isApplying)
                Text("about 15 s")
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.textMuted)
            }
            if let auditError {
                Text(auditError)
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, OpsekSpacing.lg)
    }

    private var auditingState: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.md) {
            HStack(spacing: OpsekSpacing.md) {
                ProgressView()
                    .controlSize(.regular)
                    .tint(OpsekColors.accent)
                Text("Running checks")
                    .opsekFont(.titleSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
            }
            Text("Firewall, SSH, permissions, updates and more. Read-only. Nothing is being changed.")
                .opsekFont(.caption)
                .foregroundStyle(OpsekColors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, OpsekSpacing.lg)
        .accessibilityElement(children: .combine)
    }

    private func doneState(_ output: RunSecurityAuditUseCase.Output) -> some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.sm) {
                Text(scoreText(output.score))
                    .font(.system(size: 56, weight: .bold, design: .default))
                    .monospacedDigit()
                    .foregroundStyle(OpsekColors.accent)
                Text("/ 100")
                    .opsekFont(.mono)
                    .foregroundStyle(OpsekColors.textMuted)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Security score"))
            .accessibilityValue(Text(accessibilityScore(output.score)))

            Text(verdict(for: output.score) + ".")
                .opsekFont(.titleSmall)
                .foregroundStyle(OpsekColors.textPrimary)

            levelChips(output.summary)

            if let lastAuditedAt {
                Text("Checked \(lastAuditedAt, format: .relative(presentation: .named)). Re-run after changing settings.")
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let auditError {
                Text(auditError)
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, OpsekSpacing.lg)
    }

    /// Passed / Warnings / Failed chips. Each opens the level's detail sheet,
    /// preserving the drill-down the old segmented strip offered.
    private func levelChips(_ summary: SecurityAuditSummary) -> some View {
        HStack(spacing: OpsekSpacing.sm) {
            chipButton(level: .success, count: summary.successCount, word: "passed", badge: .success)
            if summary.warningCount > 0 {
                chipButton(level: .warning, count: summary.warningCount, word: "warnings", badge: .warning)
            }
            if summary.errorCount > 0 {
                chipButton(level: .error, count: summary.errorCount, word: "to fix", badge: .warning)
            }
        }
    }

    private func chipButton(
        level: SecurityCheckLevel,
        count: Int,
        word: String,
        badge: StatusBadge.Level
    ) -> some View {
        Button {
            onSelectLevel(level)
        } label: {
            StatusBadge("\(count) \(word)", level: badge)
        }
        .buttonStyle(.plain)
        .help("View details")
        .accessibilityLabel(Text("\(count) \(word)"))
        .accessibilityHint(Text("Opens detailed results"))
    }

    // MARK: - Copy

    private var tickCaption: String {
        guard let summary = output?.summary, !summary.isEmpty else {
            // The CTA row already carries the duration; repeating it here
            // read as noise.
            return "Read-only"
        }
        return "\(summary.successCount) / \(summary.scoredCount) passed · read-only"
    }

    private func scoreText(_ score: Int?) -> String {
        score.map(String.init) ?? "-"
    }

    private func accessibilityScore(_ score: Int?) -> String {
        score.map { "\($0) out of 100" } ?? "No score yet"
    }

    private func verdict(for score: Int?) -> String {
        guard let score else { return "No score yet" }
        switch score {
        case 90...: return "Hardened"
        case 70..<90: return "Mostly hardened"
        case 50..<70: return "Needs hardening"
        default: return "At risk"
        }
    }
}

#if canImport(PreviewsMacros)
#Preview("Idle") {
    SecurityScoreCard(
        output: nil,
        isAuditing: false,
        isApplying: false,
        auditError: nil,
        lastAuditedAt: nil,
        onRunAudit: {},
        onSelectLevel: { _ in }
    )
    .frame(width: 360, height: 300)
    .padding()
    .background(OpsekColors.background)
}

#Preview("Done") {
    SecurityScoreCard(
        output: .init(
            summary: SecurityAuditSummary(results: [
                .init(level: .success, message: "FileVault is enabled", category: .security),
                .init(level: .error, message: "Firewall disabled", category: .network),
                .init(level: .warning, message: "Bluetooth on", category: .network)
            ]),
            score: 61
        ),
        isAuditing: false,
        isApplying: false,
        auditError: nil,
        lastAuditedAt: .now,
        onRunAudit: {},
        onSelectLevel: { _ in }
    )
    .frame(width: 360, height: 320)
    .padding()
    .background(OpsekColors.background)
}
#endif
