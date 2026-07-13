import SwiftUI
import DesignSystem

/// Tail-style log viewer driven by a pre-classified `[LogLine]` array.
/// Identifiers are stable across re-publish so LazyVStack actually reuses
/// rows; auto-scroll only fires when `isStreaming == true` and a new line
/// arrived.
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
            // Terminal-style: each line stays on its own row and the box scrolls
            // both ways. Wrapping mono lines (long file paths, the banner, prose
            // summaries) reads as an unreadable mess at popup width; single-line
            // rows with horizontal scroll stay legible.
            ScrollView([.vertical, .horizontal]) {
                LazyVStack(alignment: .leading, spacing: 3) {
                    ForEach(lines) { line in
                        Text(line.text)
                            .opsekFont(.mono)
                            .foregroundStyle(line.color)
                            .textSelection(.enabled)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .padding(OpsekSpacing.md)
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.updatesFrequently)
            }
            .frame(maxHeight: maxHeight)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                    .fill(OpsekColors.background)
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
