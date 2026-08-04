import SwiftUI
import Domain
import DesignSystem

/// Left card of the status board. Three states, matching the prototype:
///   - idle: "Not scanned yet." with the hero Run CTA
///   - scanning: live percent with the current check name underneath
///   - done: the big score with passed / to fix chips and the scan time
///
/// "Run scan again" lives in the kicker row and only appears once a scan
/// has completed. The chips are informational pills, not buttons.
struct SecurityScoreCard: View {
    let output: RunSecurityAuditUseCase.Output?
    let isAuditing: Bool
    /// True when an apply or restore changed the system after this score
    /// was measured. Shows the "Out of date" chip until the next scan.
    let isStale: Bool
    let auditError: String?
    let lastAuditedAt: Date?
    /// Rows received so far by the in-flight scan (empty when idle/done).
    let liveResults: [SecurityCheckResult]
    /// Script narration for the check currently running.
    let currentCheckMessage: String?
    /// Estimated scored-check total for the running scan (drives the percent
    /// label and the pending tick bars).
    let expectedCheckCount: Int
    let onRunAudit: () -> Void

    @Environment(\.opsekUIScale) private var uiScale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Security score")
                    .kicker()
                    .foregroundStyle(OpsekColors.textMuted)
                Spacer()
                if output != nil && !isAuditing {
                    SecondaryButton("Run scan again") {
                        onRunAudit()
                    }
                }
            }
            .frame(minHeight: 32)

            // Fixed middle zone, like the prototype's 136px band: the card
            // never changes height when it moves between idle, scanning and
            // done, so the board stays perfectly still.
            Group {
                if isAuditing {
                    scanningState
                } else if let output {
                    doneState(output)
                } else {
                    idleState
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 136 * uiScale)
            .clipped()

            Spacer(minLength: OpsekSpacing.sm)

            VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
                if isAuditing {
                    TickStrip(
                        results: liveResults,
                        expectedCount: max(expectedCheckCount, liveResults.count),
                        activeTick: true
                    )
                } else {
                    TickStrip(results: output?.summary.scoredResults ?? [])
                }
                Text(tickCaption)
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.textMuted)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.2), value: liveResults.count)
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
            Text("Not scanned yet.")
                .opsekFont(.titleSmall)
                .foregroundStyle(OpsekColors.textPrimary)
            PrimaryButton("Run security scan") {
                onRunAudit()
            }
            .disabled(isAuditing)
            if let auditError {
                Text(auditError)
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, OpsekSpacing.lg)
    }

    /// Live scan: the percent counts up as rows land, with the script's
    /// narration line underneath, mirroring the prototype's animation.
    private var scanningState: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.sm) {
                Text("\(livePercent)")
                    .opsekNumeral(54)
                    .monospacedDigit()
                    .foregroundStyle(OpsekColors.accent)
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.25), value: livePercent)
                Text("%")
                    .opsekFont(.mono)
                    .foregroundStyle(OpsekColors.textMuted)
                Spacer()
                Circle()
                    .fill(OpsekColors.accent)
                    .frame(width: 8, height: 8)
                    .modifier(PulseEffect())
            }
            Text(currentCheckMessage.map(CheckTitleCatalog.title(for:)) ?? "Starting checks")
                .opsekFont(.mono)
                .foregroundStyle(OpsekColors.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.vertical, OpsekSpacing.lg)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Running checks, \(livePercent) percent"))
    }

    private var livePercent: Int {
        let expected = max(expectedCheckCount, liveResults.count, 1)
        return min(Int((Double(liveResults.count) / Double(expected)) * 100), 99)
    }

    private func doneState(_ output: RunSecurityAuditUseCase.Output) -> some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.sm) {
                Text(scoreText(output.score))
                    .opsekNumeral(54)
                    .monospacedDigit()
                    .foregroundStyle(OpsekColors.accent)
                Text("/ 100")
                    .opsekFont(.mono)
                    .foregroundStyle(OpsekColors.textMuted)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Security score"))
            .accessibilityValue(Text(accessibilityScore(output.score)))

            levelChips(output.summary)

            if let lastAuditedAt {
                Text("scanned \(lastAuditedAt.formatted(date: .omitted, time: .shortened))")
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

    /// Passed / to fix pills, plus the stale flag after an apply. "To fix"
    /// covers every finding (warnings and errors), matching the Fix button.
    private func levelChips(_ summary: SecurityAuditSummary) -> some View {
        let toFix = summary.warningCount + summary.errorCount
        return HStack(spacing: OpsekSpacing.xs) {
            StatusBadge("\(summary.successCount) passed", level: .success, compact: true)
            if toFix > 0 {
                StatusBadge("\(toFix) to fix", level: .warning, compact: true)
            }
            if isStale {
                StatusBadge("⚠ Out of date", level: .danger, compact: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Copy

    private var tickCaption: String {
        if isAuditing {
            let expected = max(expectedCheckCount, liveResults.count)
            return String(format: "%02d / %d checks", liveResults.count, expected)
        }
        if let summary = output?.summary, !summary.isEmpty {
            return String(format: "%02d / %d checks", summary.scoredCount, summary.scoredCount)
        }
        return String(format: "00 / %d checks", expectedCheckCount)
    }

    private func scoreText(_ score: Int?) -> String {
        score.map(String.init) ?? "-"
    }

    private func accessibilityScore(_ score: Int?) -> String {
        score.map { "\($0) out of 100" } ?? "No score yet"
    }
}

/// Gentle repeating pulse for the live-scan indicator dot. Honors the
/// system reduce-motion preference by staying static.
private struct PulseEffect: ViewModifier {
    @State private var pulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(pulsing ? 1 : 0.4)
            .scaleEffect(pulsing ? 1.2 : 1)
            .animation(
                reduceMotion ? nil : .easeInOut(duration: 0.9).repeatForever(autoreverses: true),
                value: pulsing
            )
            .onAppear { pulsing = true }
    }
}

#if canImport(PreviewsMacros)
#Preview("Idle") {
    SecurityScoreCard(
        output: nil,
        isAuditing: false,
        isStale: false,
        auditError: nil,
        lastAuditedAt: nil,
        liveResults: [],
        currentCheckMessage: nil,
        expectedCheckCount: 20,
        onRunAudit: {}
    )
    .frame(width: 360, height: 300)
    .padding()
    .background(OpsekColors.background)
}

#Preview("Scanning") {
    SecurityScoreCard(
        output: nil,
        isAuditing: true,
        isStale: false,
        auditError: nil,
        lastAuditedAt: nil,
        liveResults: [
            .init(level: .success, message: "FileVault is enabled", category: .security),
            .init(level: .error, message: "Firewall disabled", category: .network)
        ],
        currentCheckMessage: "Checking Gatekeeper compliance",
        expectedCheckCount: 20,
        onRunAudit: {}
    )
    .frame(width: 360, height: 320)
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
        isStale: true,
        auditError: nil,
        lastAuditedAt: .now,
        liveResults: [],
        currentCheckMessage: nil,
        expectedCheckCount: 20,
        onRunAudit: {}
    )
    .frame(width: 360, height: 320)
    .padding()
    .background(OpsekColors.background)
}
#endif
