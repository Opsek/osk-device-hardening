import SwiftUI
import Domain
import DesignSystem
import SharedFeatureUI

/// The Dashboard: a hero band with the score card and the category bento,
/// over the full results table. The only actions here are read-only scans
/// and the "Fix N findings" hand-off, which pre-selects the failing modules
/// on the Modules screen. Applying happens only on that screen.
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
        // Fixed board: the page itself never scrolls. The hero band keeps its
        // natural size, and the results card takes the remaining window
        // height in every state, so finishing a scan cannot expand the card.
        // The row list inside the card is the only scroll surface on this
        // screen. A second outer scroller would capture the wheel events.
        VStack(alignment: .leading, spacing: OpsekSpacing.md) {
            boardSection
            AuditResultsTable(
                review: viewModel.review,
                liveResults: viewModel.liveResults,
                isAuditing: viewModel.isAuditing,
                expectedCheckCount: viewModel.expectedCheckCount,
                onFixFindings: {
                    let ids = viewModel.review.fixIDs
                    guard !viewModel.isAuditing, !ids.isEmpty else { return }
                    onFixFindings(ids)
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, OpsekSpacing.xl)
        .padding(.top, OpsekSpacing.lg)
        .padding(.bottom, OpsekSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(OpsekColors.background)
        .announcesError(viewModel.auditError)
        // No auto-task. Nothing privileged runs without an explicit user
        // click: the scan starts from the Run button or the menu bar item.
    }

    // MARK: - Sections

    /// The score card owns the idle, scanning, and done states. The bento
    /// follows them, so the board never jumps between layouts.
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

    /// Summary for the category bento. During a scan it is the partial live
    /// summary, so the cells fill in as results arrive. Otherwise it is the
    /// last full audit.
    private var boardSummary: SecurityAuditSummary? {
        viewModel.isAuditing ? viewModel.liveSummary : viewModel.summary
    }
}
