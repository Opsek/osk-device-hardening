import SwiftUI
import DesignSystem

/// Tail-style log viewer driven by a pre-classified `[LogLine]` array.
/// Identifiers are stable across re-publish so LazyVStack actually reuses
/// rows; auto-scroll only fires when `isStreaming == true` and a new line
/// arrived.
///
/// Handoff mResult log panel: a terminal moment on a FIXED `#1b2122`
/// background in both themes (not a dynamic token), mono 11 at ~1.65 line
/// height, single-line rows clipped with a tail ellipsis, vertical scroll
/// only. Line colors are derived at render time from the kind and the
/// line's own prefix, like the handoff's per-line colors.
public struct LiveLogView: View {
    public let lines: [LogLine]
    public let isStreaming: Bool
    public let maxHeight: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        lines: [LogLine],
        isStreaming: Bool,
        maxHeight: CGFloat = 260
    ) {
        self.lines = lines
        self.isStreaming = isStreaming
        self.maxHeight = maxHeight
    }

    public var body: some View {
        ScrollViewReader { proxy in
            // Terminal-style: each line stays on its own row and clips with
            // an ellipsis rather than wrapping. Wrapped mono lines (long
            // file paths, the banner, prose summaries) read as an unreadable
            // mess at popup width.
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 5) {
                    ForEach(lines) { line in
                        Text(line.text)
                            .opsekFont(.mono)
                            .foregroundStyle(color(for: line))
                            .textSelection(.enabled)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, OpsekSpacing.md)
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.updatesFrequently)
                .opsekOverlayScrollers()
            }
            .frame(maxHeight: maxHeight)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.banner, style: .continuous)
                    .fill(LogPanel.background)
            )
            .onChange(of: lines.last?.id) { _ in
                guard isStreaming, let last = lines.last else { return }
                // Jump without animation while streaming: per-line animations
                // stack up and thrash the scroll view during a fast stream.
                // Reduce Motion users get the same instant, non animated jump,
                // so no withAnimation is used in either case.
                proxy.scrollTo(last.id, anchor: .bottom)
                // Announce failures as they stream so VoiceOver users hear them.
                // Info/success/plain lines are not announced to avoid flooding.
                if last.kind == .warning || last.kind == .error {
                    postAccessibilityAnnouncement(last.text)
                }
            }
        }
    }

    /// Handoff log colors on the fixed dark panel: "$" command lines are
    /// white, "[ ok ]" / success green, "[plan]" / info white at 55%, "--"
    /// summary lines orange. Warnings and errors keep their semantic
    /// foregrounds so a partial apply still reads.
    private func color(for line: LogLine) -> Color {
        let trimmed = line.text.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("$") { return LogPanel.ink }
        if trimmed.hasPrefix("--") { return LogPanel.summaryOrange }
        switch line.kind {
        case .success: return LogPanel.okGreen
        case .warning: return LogPanel.warningOrange
        case .error:   return OpsekColors.danger
        case .info, .plain: return LogPanel.inkMuted
        }
    }
}

/// Fixed palette for the dark log panel. The panel is `#1b2122` in BOTH
/// themes by design (a terminal, not a content surface), so its inks are
/// fixed values too, not theme-resolving tokens.
private enum LogPanel {
    static let background = color(0x1B2122)
    static let ink = color(0xFFFFFF)
    static let inkMuted = color(0xFFFFFF, 0.55)
    static let okGreen = color(0x7FBF94)
    static let summaryOrange = color(0xFF8530)
    static let warningOrange = color(0xFF9A52)

    private static func color(_ rgb: UInt32, _ alpha: Double = 1) -> Color {
        Color(
            .sRGB,
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255,
            opacity: alpha
        )
    }
}

#if canImport(PreviewsMacros)
#Preview {
    LiveLogView(
        lines: [
            LogLine(id: 0, text: "[2026-05-24 12:00:01] [INFO] Starting audit", kind: .info),
            LogLine(id: 1, text: "[2026-05-24 12:00:02] [SUCCESS] ✓ FileVault enabled", kind: .success),
            LogLine(id: 2, text: "[2026-05-24 12:00:02] [WARNING] ⚠ Bluetooth advertising still on", kind: .warning),
            LogLine(id: 3, text: "[2026-05-24 12:00:03] [ERROR] ✗ Gatekeeper disabled", kind: .error),
            LogLine(id: 4, text: "Some unprefixed log line that goes through the muted style.", kind: .plain)
        ],
        isStreaming: false
    )
    .padding(OpsekSpacing.xl)
    .background(OpsekColors.background)
}
#endif
