import SwiftUI
import AppKit
import DesignSystem

public struct OnboardingView: View {
    @StateObject private var viewModel: OnboardingViewModel
    @Environment(\.scenePhase) private var scenePhase
    let onOpenURL: (URL) -> Void

    public init(viewModel: OnboardingViewModel, onOpenURL: @escaping (URL) -> Void) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.onOpenURL = onOpenURL
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(OpsekColors.border)
            PermissionsStep(
                statuses: viewModel.permissionStatuses,
                requirements: OnboardingViewModel.requiredPermissions,
                onOpenURL: onOpenURL
            )
            .frame(maxHeight: .infinity)
            Divider().overlay(OpsekColors.border)
            footer
        }
        .frame(minWidth: 640, minHeight: 540)
        .background(OpsekColors.background)
        .task {
            await viewModel.refreshPermissions()
        }
        // Re-check when the user comes back from System Settings after granting
        // a permission, so the gate updates without a manual "Re-check" button.
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .active {
                Task { await viewModel.refreshPermissions() }
            }
        }
    }

    // MARK: - Header

    /// Brand mark + single-line title. No step indicator and no Skip: this is a
    /// one-screen permission gate, not a wizard.
    private var header: some View {
        HStack(spacing: OpsekSpacing.sm) {
            OpsekMark(size: 22)
            Text("macOS hardening")
                .opsekFont(.titleSmall)
                .foregroundStyle(OpsekColors.textPrimary)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, OpsekSpacing.xl)
        .padding(.vertical, OpsekSpacing.md)
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            // An honest escape: you either grant the permissions or you quit.
            // This does NOT bypass the gate into the app, so the hard gate holds,
            // but the onboarding is never an inescapable trap.
            SecondaryButton("Quit") {
                NSApplication.shared.terminate(nil)
            }
            Spacer()
            PrimaryButton("Continue", systemImage: "arrow.right") {
                Task { await viewModel.finish() }
            }
            .keyboardShortcut(.defaultAction)
            // Hard gate: cannot proceed until administrator + Full Disk Access
            // are both granted.
            .disabled(!viewModel.allRequiredPermissionsGranted)
        }
        .padding(.horizontal, OpsekSpacing.xl)
        .padding(.vertical, OpsekSpacing.md)
    }
}
