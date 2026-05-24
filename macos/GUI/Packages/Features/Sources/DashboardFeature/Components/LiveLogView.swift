import SwiftUI
import Domain
import DesignSystem

/// Tail-style log viewer with per-line colorization for `[SUCCESS]`,
/// `[WARNING]`, `[ERROR]` and `[INFO]` tags, monospace font, automatic
/// scroll-to-bottom while the stream is producing, and selectable text.
public struct LiveLogView: View {
    let raw: String
    let isStreaming: Bool

    public init(raw: String, isStreaming: Bool) {
        self.raw = raw
        self.isStreaming = isStreaming
    }

    public var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(parsedLines.indices, id: \.self) { index in
                        Text(parsedLines[index].text)
                            .font(OpsekTypography.mono)
                            .foregroundStyle(parsedLines[index].color)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(index)
                    }
                }
                .padding(OpsekSpacing.md)
            }
            .frame(maxHeight: 260)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                    .fill(OpsekColors.background)
            )
            .onChange(of: parsedLines.count) { _ in
                guard isStreaming, let last = parsedLines.indices.last else { return }
                withAnimation(.linear(duration: 0.12)) {
                    proxy.scrollTo(last, anchor: .bottom)
                }
            }
        }
    }

    /// Splits `raw` into colored lines on the fly. Cheap enough for the
    /// expected log size (hundreds of lines); switch to a buffered store
    /// if a future workflow generates many thousands.
    private var parsedLines: [ColoredLine] {
        raw
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { ColoredLine(text: String($0)) }
    }

    struct ColoredLine: Identifiable, Hashable {
        let id = UUID()
        let text: String

        var color: Color {
            let upper = text.uppercased()
            if upper.contains("[SUCCESS]") || upper.contains("[OK]") || upper.contains("[PASS]") {
                return OpsekColors.success
            }
            if upper.contains("[WARNING]") || upper.contains("[WARN]") {
                return OpsekColors.warning
            }
            if upper.contains("[ERROR]") || upper.contains("[FAIL]") || upper.contains("[FAILED]") {
                return OpsekColors.danger
            }
            if upper.contains("[INFO]") {
                return OpsekColors.info
            }
            return OpsekColors.textSecondary
        }
    }
}

#Preview {
    LiveLogView(raw: """
    [2026-05-24 12:00:01] [INFO] Starting audit
    [2026-05-24 12:00:02] [SUCCESS] ✓ FileVault enabled
    [2026-05-24 12:00:02] [WARNING] ⚠ Bluetooth advertising still on
    [2026-05-24 12:00:03] [ERROR] ✗ Gatekeeper disabled
    Some unprefixed log line that goes through the muted style.
    """, isStreaming: false)
    .padding(OpsekSpacing.xl)
    .background(OpsekColors.background)
}
