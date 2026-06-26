import SwiftUI
import DesignSystem

/// Outcome of a completed Apply or Restore, surfaced as a friendly modal so the
/// user gets a clear confirmation instead of a raw shell log left on the page.
/// The full transcript stays one tap away under "Show technical log", which
/// keeps the honest-UX promise (nothing hidden) without the noise of a banner
/// and a wall of `Restored /Library/...` lines on every run.
public struct OperationResult: Identifiable, Sendable {
    public enum Kind: Sendable {
        case success
        case warning
        case failure
    }

    /// One label/value row in the summary card (e.g. "Profile: Recommended").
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
    public let log: [LogLine]?

    public init(
        id: UUID = UUID(),
        kind: Kind,
        title: String,
        message: String,
        facts: [Fact] = [],
        log: [LogLine]? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.message = message
        self.facts = facts
        self.log = log
    }
}

/// Presents an `OperationResult` as a calm, branded confirmation sheet: a
/// status badge, a headline, a short message, the key facts, and an optional
/// collapsible technical log. One primary "Done" action dismisses it.
public struct OperationResultSheet: View {
    public let result: OperationResult
    public let onDismiss: () -> Void
    @State private var showLog = false

    public init(result: OperationResult, onDismiss: @escaping () -> Void) {
        self.result = result
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.lg) {
            badge
            VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
                Text(result.title)
                    .opsekFont(.titleMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(result.message)
                    .opsekFont(.bodyMedium)
                    .foregroundStyle(OpsekColors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !result.facts.isEmpty {
                factsCard
            }

            if !displayLog.isEmpty {
                logDisclosure(displayLog)
            }

            HStack {
                Spacer()
                PrimaryButton("Done", systemImage: "checkmark") {
                    onDismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(OpsekSpacing.xl)
        .frame(minWidth: 480, maxWidth: 620)
        .background(OpsekColors.surface)
    }

    private var badge: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(0.15))
                .frame(width: 56, height: 56)
            Image(systemName: symbol)
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(tint)
        }
        .accessibilityHidden(true)
    }

    private var factsCard: some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.xs) {
            ForEach(result.facts) { fact in
                HStack(alignment: .firstTextBaseline) {
                    Text(fact.label)
                        .opsekFont(.caption)
                        .foregroundStyle(OpsekColors.textMuted)
                        .frame(minWidth: 84, alignment: .leading)
                        .fixedSize(horizontal: true, vertical: false)
                    Text(fact.value)
                        .opsekFont(.mono)
                        .foregroundStyle(OpsekColors.textPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(OpsekSpacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.small, style: .continuous)
                .fill(OpsekColors.surfaceElevated)
        )
    }

    private func logDisclosure(_ log: [LogLine]) -> some View {
        DisclosureGroup(isExpanded: $showLog) {
            LiveLogView(lines: log, isStreaming: false, maxHeight: 220)
                .padding(.top, OpsekSpacing.xs)
        } label: {
            Text("Show technical log")
                .opsekFont(.labelMedium)
                .foregroundStyle(OpsekColors.textSecondary)
        }
        .tint(OpsekColors.textSecondary)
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
        case .success: return "checkmark.seal.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .failure: return "xmark.octagon.fill"
        }
    }

    /// The log with shell decoration removed, so "Show technical log" reads like
    /// real output instead of a mangled ASCII banner. Drops the script's banner
    /// block, the machine-readable `OPSEK_*` sentinels, leftover box-drawing, and
    /// blank lines. The underlying `result.log` is left untouched.
    private var displayLog: [LogLine] {
        guard let log = result.log else { return [] }
        return Self.cleaned(log)
    }

    static func cleaned(_ lines: [LogLine]) -> [LogLine] {
        var out = lines
        // Remove the decorative banner as a block: top border to bottom border,
        // inclusive (this also takes the borderless version line in its middle).
        if let top = out.firstIndex(where: { $0.text.contains("╔") }),
           let bottom = out.firstIndex(where: { $0.text.contains("╚") }),
           bottom >= top {
            out.removeSubrange(top...bottom)
        }
        return out.filter { line in
            let trimmed = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { return false }
            if isMachineSentinel(trimmed) { return false }
            // Any stray Unicode box-drawing glyph (U+2500...U+257F) is decoration.
            if trimmed.unicodeScalars.contains(where: { (0x2500...0x257F).contains($0.value) }) {
                return false
            }
            return true
        }
    }

    /// True for the all-caps `OPSEK_APPLY_OK` / `OPSEK_ROLLBACK_OK` style markers
    /// the scripts print for the app to parse. They mean nothing to a human.
    static func isMachineSentinel(_ trimmed: String) -> Bool {
        guard trimmed.hasPrefix("OPSEK_") else { return false }
        return trimmed.allSatisfy { $0.isUppercase || $0.isNumber || $0 == "_" }
    }
}
