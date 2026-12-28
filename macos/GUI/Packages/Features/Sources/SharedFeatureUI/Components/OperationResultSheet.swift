import SwiftUI
import AppKit
import Domain
import DesignSystem
import Localization

/// Copy only known status tokens and aggregate counts. A log can contain
/// usernames, full paths, command arguments and arbitrary stderr.
enum DiagnosticSummary {
    static func render(_ result: OperationResult) -> String {
        let lines = result.log ?? []
        var rows = [
            "Opsek Hardening",
            "Result: \(result.kind)",
            "Failed steps: \(result.failedSteps.count)",
            "Errors in log: \(lines.filter { $0.kind == .error }.count)",
            "Warnings in log: \(lines.filter { $0.kind == .warning }.count)"
        ]
        for line in lines {
            let fields = line.text.split(separator: " ")
            if fields.count == 3, fields[0] == "OPSEK_MODULE",
               let module = ModuleCatalog.module(with: String(fields[1])),
               ["OK", "FAILED", "MANUAL"].contains(String(fields[2])) {
                rows.append("\(module.id): \(fields[2])")
            } else if fields.first == "OPSEK_ROLLBACK_PARTIAL" {
                rows.append("Restore: partial")
            } else if line.text == "OPSEK_ROLLBACK_OK" {
                rows.append("Restore: completed")
            }
        }
        return rows.joined(separator: "\n")
    }
}

/// Outcome of a completed Apply or Restore, surfaced as a friendly modal so the
/// user gets a clear confirmation instead of a raw shell log left on the page.
public struct OperationResult: Identifiable, Sendable {
    public enum Kind: Sendable {
        case success
        case warning
        case failure
    }

    /// One label and value row in the summary card, for example
    /// "Profile: Recommended".
    public struct Fact: Identifiable, Sendable {
        public let id: Int
        public let label: String
        public let value: String
        public init(id: Int, label: String, value: String) {
            self.id = id
            self.label = label
            self.value = value
        }
    }

    public let id: UUID
    public let kind: Kind
    public let title: String
    public let message: String
    public let facts: [Fact]
    public let failedSteps: [String]
    public let log: [LogLine]?

    public init(
        id: UUID = UUID(),
        kind: Kind,
        title: String,
        message: String,
        facts: [Fact] = [],
        failedSteps: [String] = [],
        log: [LogLine]? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.message = message
        self.facts = facts
        self.failedSteps = failedSteps
        self.log = log
    }
}

/// Presents an `OperationResult` the way the prototype does: an inline
/// status icon and headline, a short message, mono fact rows, a collapsible
/// "Show technical log" section fed by the streamed transcript, and the
/// footer buttons. After a preview the caller can add a primary "Apply now"
/// action. "Done" then takes the secondary role.
public struct OperationResultSheet: View {
    public let result: OperationResult
    public let onDismiss: () -> Void
    public let primaryActionTitle: String?
    public let onPrimaryAction: (() -> Void)?

    @State private var showLog = false
    @State private var copied = false
    @Environment(\.opsekUIScale) private var uiScale

    public init(
        result: OperationResult,
        onDismiss: @escaping () -> Void,
        primaryActionTitle: String? = nil,
        onPrimaryAction: (() -> Void)? = nil
    ) {
        self.result = result
        self.onDismiss = onDismiss
        self.primaryActionTitle = primaryActionTitle
        self.onPrimaryAction = onPrimaryAction
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 21 * uiScale, weight: .medium))
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
                Text(result.title)
                    .opsekFont(.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }

            Text(result.message)
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.t65)
                .fixedSize(horizontal: false, vertical: true)

            if !result.failedSteps.isEmpty {
                failedStepsSection
            }

            if !result.facts.isEmpty {
                factsCard
            }

            if let log = result.log, !log.isEmpty {
                logSection(log)
            }

            HStack {
                if let log = result.log, !log.isEmpty {
                    Button {
                        let pasteboard = NSPasteboard.general
                        pasteboard.clearContents()
                        copied = pasteboard.setString(DiagnosticSummary.render(result), forType: .string)
                    } label: {
                        Label(String(localized: copied ? L.Common.summaryCopied : L.Common.copySummary),
                              systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    .buttonStyle(OpsekButtonStyle(.ghost, size: .sm))
                }
                Spacer()
                if let primaryActionTitle, let onPrimaryAction {
                    OpsekButton(.secondary, String(localized: L.Common.done)) {
                        onDismiss()
                    }
                    .keyboardShortcut(.cancelAction)
                    OpsekButton(.primary, primaryActionTitle) {
                        onPrimaryAction()
                    }
                    .keyboardShortcut(.defaultAction)
                } else {
                    OpsekButton(.primary, String(localized: L.Common.done)) {
                        onDismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(OpsekSpacing.xl)
        .frame(width: 600 * uiScale)
        // Handoff mResult: max-height min(660px, window - 40px). The modal
        // host applies the window side. Here the cap compresses the flexible
        // log panel first, like the flex column of the prototype.
        .frame(maxHeight: 660 * uiScale)
    }

    private var failedStepsSection: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
            Text(String(localized: L.Common.failedSteps))
                .opsekFont(.labelMedium)
                .foregroundStyle(OpsekColors.textPrimary)
            ScrollView {
                VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                    ForEach(result.failedSteps, id: \.self) { step in
                        HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.sm) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(OpsekColors.warning)
                            Text(step)
                                .opsekFont(.caption)
                                .foregroundStyle(OpsekColors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                    }
                }
                .opsekScrollIndicators()
            }
            .frame(maxHeight: 160)
        }
        .padding(OpsekSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
        )
    }

    /// Mono fact rows (handoff fact table). The `card2` rows sit on a
    /// `line07` container, so the 1px gaps between rows read as hairlines.
    private var factsCard: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(result.facts) { fact in
                HStack(alignment: .firstTextBaseline, spacing: OpsekSpacing.md) {
                    Text(fact.label)
                        .kicker()
                        .foregroundStyle(OpsekColors.t45)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: OpsekSpacing.md)
                    Text(fact.value)
                        .opsekFont(.mono)
                        .foregroundStyle(OpsekColors.textPrimary)
                        .textSelection(.enabled)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(OpsekColors.card2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.banner, style: .continuous)
                .fill(OpsekColors.line07)
        )
        .clipShape(RoundedRectangle(cornerRadius: OpsekSpacing.Radius.banner, style: .continuous))
    }

    private func logSection(_ log: [LogLine]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                withAnimation(.easeOut(duration: 0.18)) {
                    showLog.toggle()
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "chevron.right")
                        .opsekFont(.iconSmall)
                        .rotationEffect(.degrees(showLog ? 90 : 0))
                        .accessibilityHidden(true)
                    Text(String(localized: L.Common.showTechnicalLog))
                        .opsekFont(.labelSmall)
                }
                .foregroundStyle(OpsekColors.textPrimary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(String(localized: L.Common.showTechnicalLog)))
            .accessibilityValue(Text(showLog ? String(localized: L.Common.expanded) : String(localized: L.Common.collapsed)))

            if showLog {
                LiveLogView(lines: log, isStreaming: false, maxHeight: 220)
            }
        }
    }

    private var tint: Color {
        switch result.kind {
        case .success: return OpsekColors.success
        case .warning: return OpsekColors.warning
        case .failure: return OpsekColors.danger
        }
    }

    private var symbol: String {
        switch result.kind {
        case .success: return "checkmark.shield"
        case .warning: return "exclamationmark.triangle.fill"
        case .failure: return "xmark.octagon.fill"
        }
    }
}
