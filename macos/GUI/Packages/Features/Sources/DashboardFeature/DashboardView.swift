import SwiftUI
import Domain
import DesignSystem
import SharedFeatureUI

/// The Dashboard, shaped like the prototype: a hero band (score card on the
/// left, category bento on the right) over the full results table. The
/// only actions here are read-only scans and the "Fix N findings" hand-off
/// that pre-selects the failing modules on the Modules screen; applying
/// lives entirely on that screen.
public struct DashboardView: View {
    @StateObject private var viewModel: DashboardViewModel
    private let onFixFindings: (Set<String>) -> Void

    public init(
        viewModel: DashboardViewModel,
        onFixFindings: @escaping (Set<String>) -> Void = { _ in }
    ) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.onFixFindings = onFixFindings
    }
    @Environment(\.opsekUIScale) private var uiScale

    public var body: some View {
        // The board fills the whole available height: the hero band keeps
        // its natural size and the results card stretches to the bottom
        // edge, identical in all three states (idle / scanning / done).
        // The ScrollView only kicks in below the minimum content height.
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: OpsekSpacing.md) {
                    boardSection
                    AuditResultsTable(
                        summary: viewModel.summary,
                        liveResults: viewModel.liveResults,
                        isAuditing: viewModel.isAuditing,
                        expectedCheckCount: viewModel.expectedCheckCount,
                        onFixFindings: {
                            onFixFindings(viewModel.failingModuleIDs)
                        }
                    )
                    .frame(maxHeight: .infinity)
                }
                .padding(OpsekSpacing.xl)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: geo.size.height, alignment: .top)
                .opsekOverlayScrollers()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OpsekColors.background)
        .announcesError(viewModel.auditError)
        // No auto-task. Nothing privileged runs without an explicit user
        // click: the scan must start from the Run button.
    }

    // MARK: - Sections

    /// The hero band: score card on the left, category bento on the right.
    /// The score card owns the idle / scanning / done states; the bento
    /// mirrors them passively so the board never jumps between layouts.
    private var boardSection: some View {
        HStack(alignment: .top, spacing: OpsekSpacing.md) {
            SecurityScoreCard(
                output: viewModel.auditOutput,
                isAuditing: viewModel.isAuditing,
                isStale: viewModel.isStale,
                auditError: viewModel.auditError,
                lastAuditedAt: viewModel.lastAuditedAt,
                liveResults: viewModel.liveResults,
                currentCheckMessage: viewModel.currentCheckMessage,
                expectedCheckCount: viewModel.expectedCheckCount,
                onRunAudit: {
                    Task { await viewModel.refreshAudit() }
                }
            )
            .frame(width: 372 * uiScale)
            .frame(maxHeight: .infinity)

            CategoryBentoGrid(
                summary: boardSummary,
                lastSummary: viewModel.summary,
                isAuditing: viewModel.isAuditing,
                activeGroup: viewModel.isAuditing ? viewModel.liveResults.last?.category : nil
            )
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// During a scan the board renders the partial live summary so cells and
    /// rows fill in as results arrive; otherwise the last full audit.
    private var boardSummary: SecurityAuditSummary? {
        viewModel.isAuditing ? viewModel.liveSummary : viewModel.summary
    }
}
