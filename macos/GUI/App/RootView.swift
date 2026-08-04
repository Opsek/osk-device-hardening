import SwiftUI
import Domain
import DesignSystem
import Localization
import SettingsFeature
import DashboardFeature
import OnboardingFeature
import ModulesFeature
import SnapshotsFeature
import MDMFeature

struct RootView: View {
    @ObservedObject var appState: AppState
    @State private var selection: SidebarSection = .dashboard
    @State private var showingPermissionSheet = false
    @State private var permissionSheetDenials:
        [(requirement: PermissionRequirement, remediation: PermissionRemediation)] = []

    var body: some View {
        // The window size drives a live zoom factor: at the 1240x820 design
        // size everything renders at the handoff's sizes, and the whole
        // interface grows proportionally on larger windows.
        GeometryReader { geo in
            HStack(spacing: 0) {
                ChromeRail(
                    selection: $selection,
                    version: appState.container.installedVersion,
                    build: appState.container.buildNumber,
                    onOpenSite: { openURL(URL(string: "https://www.opsek.io/")!) }
                )

                VStack(spacing: 0) {
                    permissionBanner
                    content
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(OpsekColors.background)
            }
            .environment(\.opsekUIScale, OpsekUIScale.scale(for: geo.size))
        }
        .sheet(isPresented: $showingPermissionSheet) {
            LockedFeatureSheet(
                title: String(localized: L.Permissions.adminRequired),
                denials: permissionSheetDenials,
                onDismiss: { showingPermissionSheet = false },
                onOpenSettings: { url in
                    showingPermissionSheet = false
                    openURL(url)
                }
            )
        }
        .fullScreenCoverIfAvailable(isPresented: Binding(
            get: { appState.shouldShowOnboarding },
            set: { _ in }
        )) {
            OnboardingView(
                viewModel: makeOnboardingViewModel(),
                onOpenURL: openURL
            )
        }
    }

    // MARK: - Detail content

    @ViewBuilder
    private var content: some View {
        switch selection {
        case .dashboard:
            DashboardView(
                viewModel: appState.dashboardViewModel,
                onFixFindings: { failingModuleIDs in
                    appState.modulesViewModel.setSelection(failingModuleIDs)
                    selection = .modules
                }
            )
        case .modules:
            ModulesView(viewModel: appState.modulesViewModel)
        case .snapshots:
            SnapshotsView(viewModel: appState.snapshotsViewModel)
        case .mdm:
            MDMView(viewModel: appState.mdmViewModel)
        case .settings:
            SettingsView(
                viewModel: appState.settingsViewModel,
                aboutViewModel: appState.aboutViewModel
            )
        }
    }

    // MARK: - Permission banner

    @ViewBuilder
    private var permissionBanner: some View {
        let denials = appState.permissionStatuses.compactMap { entry -> (PermissionRequirement, PermissionRemediation)? in
            if case .denied(let remediation) = entry.value { return (entry.key, remediation) }
            return nil
        }

        if !denials.isEmpty {
            HStack(spacing: OpsekSpacing.md) {
                Image(systemName: "exclamationmark.shield.fill")
                    .foregroundStyle(OpsekColors.accent)
                VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                    Text("\(denials.count) permission\(denials.count == 1 ? "" : "s") need attention")
                        .opsekFont(.labelMedium)
                        .foregroundStyle(OpsekColors.textPrimary)
                    Text(denials.map { String(localized: titleKey(for: $0.0)) }.joined(separator: " · "))
                        .opsekFont(.caption)
                        .foregroundStyle(OpsekColors.textSecondary)
                }
                Spacer()
                Button("Review") {
                    permissionSheetDenials = denials
                    showingPermissionSheet = true
                }
                .buttonStyle(.plain)
                .foregroundStyle(OpsekColors.accent)
            }
            .padding(OpsekSpacing.md)
            .background(OpsekColors.surface)
            .overlay(
                Rectangle()
                    .fill(OpsekColors.border)
                    .frame(height: 1),
                alignment: .bottom
            )
        }
    }

    // MARK: - Factories

    // Feature ViewModels are owned by AppState so their state survives tab
    // switches (see AppState). Onboarding is shown once via a cover, so its
    // ViewModel can be built on the spot.
    private func makeOnboardingViewModel() -> OnboardingViewModel {
        OnboardingViewModel(
            checkPermissions: appState.container.checkPermissions,
            settingsStore: appState.container.settingsStore
        )
    }

    // MARK: - Helpers

    private func titleKey(for requirement: PermissionRequirement) -> LocalizedStringResource {
        switch requirement {
        case .adminUser: return L.Permissions.adminRequired
        case .fullDiskAccess: return L.Permissions.fullDiskAccessRequired
        case .scriptTreeIntegrity: return L.Permissions.scriptTreeMissing
        }
    }

    private func openURL(_ url: URL) {
        NSWorkspace.shared.open(url)
    }
}

// MARK: - Chrome rail

/// The fixed dark navigation rail: brand lockup, "device hardening" eyebrow,
/// one pill per section (accent fill when active), version footer. Dark in
/// both themes; every color goes through the chrome tokens.
private struct ChromeRail: View {
    @Binding var selection: SidebarSection
    let version: String
    let build: String
    let onOpenSite: () -> Void

    @Environment(\.opsekUIScale) private var uiScale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onOpenSite) {
                Image("OpsekLogoOnDark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 92 * uiScale)
                    .accessibilityLabel(Text("OPSEK"))
                    .accessibilityHint(Text("Open opsek.io"))
            }
            .buttonStyle(.plain)
            // First view in the focus order: without this macOS draws its
            // accent focus ring around the logo on launch.
            .focusable(false)
            .padding(.leading, OpsekSpacing.sm)
            .help("Visit opsek.io")

            Text("Device hardening")
                .kicker()
                .foregroundStyle(OpsekColors.textOnChromeMuted)
                .padding(.top, OpsekSpacing.xs)
                .padding(.leading, OpsekSpacing.sm)
                .padding(.bottom, OpsekSpacing.lg)

            VStack(alignment: .leading, spacing: 3) {
                ForEach(SidebarSection.allCases, id: \.self) { section in
                    RailButton(
                        title: section.localizedTitle,
                        systemImage: section.systemImage,
                        isActive: selection == section
                    ) {
                        selection = section
                    }
                }
            }

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 0) {
                Rectangle()
                    .fill(OpsekColors.chromeHairline)
                    .frame(height: 1)
                Text("v\(version) (\(build))")
                    .opsekFont(.monoSmall)
                    .foregroundStyle(OpsekColors.textOnChromeMuted)
                    .padding(.top, OpsekSpacing.md)
                    .padding(.leading, OpsekSpacing.sm)
            }
        }
        .padding(.horizontal, OpsekSpacing.md)
        .padding(.top, OpsekSpacing.xl)
        .padding(.bottom, OpsekSpacing.lg)
        .frame(width: OpsekChrome.railWidth * uiScale)
        .frame(maxHeight: .infinity)
        .background(
            LinearGradient(
                colors: [OpsekColors.chromeTop, OpsekColors.chromeBottom],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }
}

private struct RailButton: View {
    let title: String
    let systemImage: String
    let isActive: Bool
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: OpsekSpacing.sm) {
                Image(systemName: systemImage)
                    .opsekFont(.iconMedium)
                    .frame(width: 20)
                Text(title)
                    .opsekFont(.labelSmall)
                Spacer(minLength: 0)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, OpsekSpacing.md)
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                    .fill(background)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .accessibilityAddTraits(isActive ? [.isSelected] : [])
    }

    private var foreground: Color {
        isActive ? OpsekColors.textOnAccent : OpsekColors.textOnChromeSecondary
    }

    private var background: Color {
        if isActive { return OpsekColors.accent }
        if isHovering { return OpsekColors.chromeHairline }
        return .clear
    }
}

enum SidebarSection: CaseIterable {
    case dashboard
    case modules
    case snapshots
    case mdm
    case settings

    var localizedTitle: String {
        switch self {
        case .dashboard: return String(localized: L.Root.Sidebar.dashboard)
        case .modules: return String(localized: L.Root.Sidebar.modules)
        case .snapshots: return String(localized: L.Root.Sidebar.snapshots)
        case .mdm: return String(localized: L.Root.Sidebar.mdm)
        case .settings: return String(localized: L.Root.Sidebar.settings)
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard: return "shield.lefthalf.filled"
        case .modules: return "square.grid.2x2"
        case .snapshots: return "clock.arrow.circlepath"
        case .mdm: return "doc.badge.gearshape"
        case .settings: return "gearshape"
        }
    }
}

/// macOS 13 doesn't have a true fullScreenCover, but `.sheet` with a large
/// frame approximates it well. This wrapper lets us swap to a proper
/// fullScreenCover on macOS 14+ later without touching call sites.
private extension View {
    @ViewBuilder
    func fullScreenCoverIfAvailable<Content: View>(
        isPresented: Binding<Bool>,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        self.sheet(isPresented: isPresented) {
            content()
        }
    }
}
