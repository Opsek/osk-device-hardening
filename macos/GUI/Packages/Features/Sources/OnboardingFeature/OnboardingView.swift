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

    /// Brand + step indicator on the left, Skip + "don't ask again" on the
    /// right. The checkbox is intentionally stacked under Skip so its scope
    /// reads visually: it modifies what Skip does, not what Next does.
    private var header: some View {
        HStack(alignment: .top) {
            HStack(spacing: OpsekSpacing.sm) {
                OpsekMark(size: 22)
                VStack(alignment: .leading, spacing: 0) {
                    Text("macOS hardening")
                        .font(OpsekTypography.titleSmall)
                        .foregroundStyle(OpsekColors.textPrimary)
                    Text(stepIndicator)
                        .font(OpsekTypography.caption)
                        .foregroundStyle(OpsekColors.textMuted)
                }
            }
            Spacer()
            progressDots
            Spacer()
            VStack(alignment: .trailing, spacing: OpsekSpacing.xxs) {
                Button("Skip") {
                    Task { await viewModel.skip() }
                }
                .buttonStyle(.plain)
                .foregroundStyle(OpsekColors.textSecondary)
                Toggle(isOn: $viewModel.dontShowAgain) {
                    Text("and don't ask again")
                        .font(OpsekTypography.caption)
                        .foregroundStyle(OpsekColors.textMuted)
                }
                .toggleStyle(.checkbox)
            }
        }
        .padding(.horizontal, OpsekSpacing.xl)
        .padding(.vertical, OpsekSpacing.md)
    }

    private var stepIndicator: String {
        let step = viewModel.currentStep
        let name: String
        switch step {
        case .permissions:      name = "Permissions"
        case .quickAudit:       name = "Quick check"
        case .dashboardPreview: name = "Ready"
        }
        return "Step \(step.ordinal) of \(OnboardingViewModel.Step.total) · \(name)"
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
            Spacer()

            if viewModel.canGoBack {
                Button("Back") { viewModel.previous() }
                    .buttonStyle(.plain)
                    .foregroundStyle(OpsekColors.textSecondary)
                    .padding(.horizontal, OpsekSpacing.md)
            }

            if viewModel.isLastStep {
                PrimaryButton("Open Dashboard", systemImage: "shield.lefthalf.filled") {
                    Task { await viewModel.finish() }
                }
                .keyboardShortcut(.defaultAction)
            } else {
                PrimaryButton("Next", systemImage: "arrow.right") {
                    viewModel.next()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, OpsekSpacing.xl)
        .padding(.vertical, OpsekSpacing.md)
    }
}
