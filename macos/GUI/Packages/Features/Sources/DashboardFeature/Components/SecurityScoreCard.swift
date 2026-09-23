import SwiftUI
import Domain
import DesignSystem
import Localization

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

    /// JetBrains Mono 14 for the "%" and "/ 100" suffixes next to the 54pt
    /// numeral (the handoff sizes them above the 11px mono token).
    private static let scoreSuffixFont = OpsekFontStyle(
        size: 14, weight: .regular, design: .monospaced, relativeTo: .body
    )

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(String(localized: L.Dashboard.scoreTitle))
                    .kicker()
                    .foregroundStyle(OpsekColors.textMuted)
                Spacer()
                if output != nil && !isAuditing {
                    SecondaryButton(String(localized: L.Dashboard.runAgain), size: .sm) {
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
                    .tracking(0.8)
                    .foregroundStyle(OpsekColors.textMuted)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.2), value: liveResults.count)
            }
        }
        .padding(.vertical, 18 * uiScale)
        .padding(.horizontal, 20 * uiScale)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                        .stroke(OpsekColors.border, lineWidth: 1)
                )
        )
    }

    // MARK: - States

    private var idleState: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.md) {
            Text(String(localized: L.Dashboard.notScanned))
                .opsekFont(.titleMedium)
                .foregroundStyle(OpsekColors.textPrimary)
            PrimaryButton(String(localized: L.Dashboard.runScan)) {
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
                    .opsekFont(Self.scoreSuffixFont)
                    .foregroundStyle(OpsekColors.textMuted)
                Spacer()
                Circle()
                    .fill(OpsekColors.accent)
                    .frame(width: 7, height: 7)
                    .modifier(PulseEffect())
            }
            Text(currentCheckMessage.map(CheckTitleCatalog.title(for:)) ?? String(localized: L.Dashboard.startingChecks))
                .opsekFont(.mono)
                .foregroundStyle(OpsekColors.t65)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.vertical, OpsekSpacing.lg)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(String(format: String(localized: L.Dashboard.runningA11y), locale: .current, livePercent)))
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
                Text(String(localized: L.Dashboard.scoreSuffix))
                    .opsekFont(Self.scoreSuffixFont)
                    .foregroundStyle(OpsekColors.textMuted)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(String(localized: L.Dashboard.scoreTitle)))
            .accessibilityValue(Text(accessibilityScore(output.score)))

            levelChips(output.summary)

            if let lastAuditedAt {
                Text(String(
                    format: String(localized: L.Dashboard.scannedAt),
                    locale: .current,
                    lastAuditedAt.formatted(date: .omitted, time: .shortened)
                ))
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
    /// Tints follow the handoff: the warning foreground sits on an accent
    /// wash, the stale chip on a 10% danger wash.
    private func levelChips(_ summary: SecurityAuditSummary) -> some View {
        let toFix = summary.warningCount + summary.errorCount
        return HStack(spacing: 6) {
            DashChip(
                String(format: String(localized: L.Dashboard.passedChip), locale: .current, summary.successCount),
                foreground: OpsekColors.success,
                background: OpsekColors.success.opacity(0.12),
                fontSize: 9.5, tracking: 0.8
            )
            if toFix > 0 {
                DashChip(
                    String(format: String(localized: L.Dashboard.toFixChip), locale: .current, toFix),
                    foreground: OpsekColors.warning,
                    background: OpsekColors.accent.opacity(0.14),
                    fontSize: 9.5, tracking: 0.8
                )
            }
            if isStale {
                DashChip(
                    String(localized: L.Dashboard.outOfDate),
                    foreground: OpsekColors.danger,
                    background: OpsekColors.danger.opacity(0.1),
                    fontSize: 9.5, tracking: 0.8
                )
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Copy

    private var tickCaption: String {
        if isAuditing {
            let expected = max(expectedCheckCount, liveResults.count)
            return String(
                format: String(localized: L.Dashboard.checksCaption),
                locale: .current,
                liveResults.count,
                expected
            )
        }
        if let summary = output?.summary, !summary.isEmpty {
            return String(
                format: String(localized: L.Dashboard.checksCaption),
                locale: .current,
                summary.scoredCount,
                summary.scoredCount
            )
        }
        return String(
            format: String(localized: L.Dashboard.checksCaption),
            locale: .current,
            0,
            expectedCheckCount
        )
    }

    private func scoreText(_ score: Int?) -> String {
        score.map(String.init) ?? "-"
    }

    private func accessibilityScore(_ score: Int?) -> String {
        score.map {
            String(format: String(localized: L.Dashboard.scoreOutOf), locale: .current, $0)
        } ?? String(localized: L.Dashboard.noScoreYet)
    }
}

/// Gentle repeating pulse for the live-scan indicator dot (handoff
/// `opkPulse`: 1.2s, opacity .45 → 1, scale 1 → 1.15). Honors the system
/// reduce-motion preference by staying static.
private struct PulseEffect: ViewModifier {
    @State private var pulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(pulsing ? 1 : 0.45)
            .scaleEffect(pulsing ? 1.15 : 1)
            .animation(
                reduceMotion ? nil : .easeInOut(duration: 1.2).repeatForever(autoreverses: true),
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
    .frame(width: 372, height: 300)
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
    .frame(width: 372, height: 320)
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
    .frame(width: 372, height: 320)
    .padding()
    .background(OpsekColors.background)
}
#endif
