import SwiftUI
import DesignSystem

/// Compact monospace log view with per-line coloring matching the dashboard
/// LiveLogView. Inlined here so ModulesFeature stays independent of
/// DashboardFeature.
struct LocalLiveLogView: View {
    let raw: String
    let isStreaming: Bool

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        Text(line.text)
                            .font(OpsekTypography.mono)
                            .foregroundStyle(line.color)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(index)
                    }
                }
                .padding(OpsekSpacing.md)
            }
            .frame(maxHeight: 280)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                    .fill(OpsekColors.background)
            )
            .onChange(of: lines.count) { _ in
                guard isStreaming, let last = lines.indices.last else { return }
                withAnimation(.linear(duration: 0.12)) {
                    proxy.scrollTo(last, anchor: .bottom)
                }
            }
        }
    }

    private var lines: [(text: String, color: Color)] {
        raw.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            let s = String(line)
            let upper = s.uppercased()
            if upper.contains("[SUCCESS]") || upper.contains("[OK]") { return (s, OpsekColors.success) }
            if upper.contains("[WARNING]") || upper.contains("[WARN]") { return (s, OpsekColors.warning) }
            if upper.contains("[ERROR]") || upper.contains("[FAIL]") { return (s, OpsekColors.danger) }
            if upper.contains("[INFO]") { return (s, OpsekColors.info) }
            return (s, OpsekColors.textSecondary)
        }
    }
}
