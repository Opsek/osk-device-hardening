import SwiftUI
import DesignSystem

public struct OnboardingView: View {
    @StateObject private var viewModel: OnboardingViewModel
    let onOpenURL: (URL) -> Void

    public init(viewModel: OnboardingViewModel, onOpenURL: @escaping (URL) -> Void) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.onOpenURL = onOpenURL
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(OpsekColors.border)
            stepContent
                .frame(maxHeight: .infinity)
            Divider().overlay(OpsekColors.border)
            footer
        }
        .frame(minWidth: 640, minHeight: 540)
        .background(OpsekColors.background)
        .task {
            await viewModel.refreshPermissions()
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            HStack(spacing: OpsekSpacing.sm) {
                Image(systemName: "shield.lefthalf.filled")
                    .foregroundStyle(OpsekColors.accent)
                Text("OPSEK Security")
                    .font(OpsekTypography.titleSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
            }
            Spacer()
            progressDots
            Spacer()
            Button("Skip") {
                Task { await viewModel.skip() }
            }
            .buttonStyle(.plain)
            .foregroundStyle(OpsekColors.textSecondary)
        }
        .padding(.horizontal, OpsekSpacing.xl)
        .padding(.vertical, OpsekSpacing.md)
    }

    private var progressDots: some View {
        HStack(spacing: OpsekSpacing.sm) {
            ForEach(OnboardingViewModel.Step.allCases, id: \.self) { step in
                Circle()
                    .fill(step.rawValue <= viewModel.currentStep.rawValue ? OpsekColors.accent : OpsekColors.surfaceElevated)
                    .frame(width: 8, height: 8)
            }
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var stepContent: some View {
        switch viewModel.currentStep {
        case .permissions:
            PermissionsStep(
                statuses: viewModel.permissionStatuses,
                onRefresh: { Task { await viewModel.refreshPermissions() } },
                onOpenURL: onOpenURL
            )
        case .quickAudit:
            QuickAuditStep(
                auditOutput: viewModel.auditOutput,
                isAuditing: viewModel.isAuditing,
                auditError: viewModel.auditError,
                onRunAudit: { Task { await viewModel.runQuickAudit() } }
            )
        case .dashboardPreview:
            DashboardPreviewStep(
                score: viewModel.auditOutput?.score,
                onFinish: { Task { await viewModel.finish() } }
            )
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            Toggle(isOn: $viewModel.dontShowAgain) {
                Text("Don't show this wizard again")
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textSecondary)
            }
            .toggleStyle(.checkbox)

            Spacer()

            if viewModel.canGoBack {
                Button("Back") { viewModel.previous() }
                    .buttonStyle(.plain)
                    .foregroundStyle(OpsekColors.textSecondary)
            }

            if viewModel.isLastStep {
                Button {
                    Task { await viewModel.finish() }
                } label: {
                    Text("Open Dashboard")
                        .font(OpsekTypography.labelMedium)
                        .foregroundStyle(.white)
                        .padding(.horizontal, OpsekSpacing.lg)
                        .padding(.vertical, OpsekSpacing.md)
                        .background(
                            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                                .fill(OpsekColors.accent)
                        )
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
            } else {
                Button {
                    viewModel.next()
                } label: {
                    Text("Next")
                        .font(OpsekTypography.labelMedium)
                        .foregroundStyle(.white)
                        .padding(.horizontal, OpsekSpacing.lg)
                        .padding(.vertical, OpsekSpacing.md)
                        .background(
                            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                                .fill(OpsekColors.accent)
                        )
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, OpsekSpacing.xl)
        .padding(.vertical, OpsekSpacing.md)
    }
}
