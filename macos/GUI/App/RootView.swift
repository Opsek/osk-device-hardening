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
        NavigationSplitView {
            sidebar
        } detail: {
            VStack(spacing: 0) {
                permissionBanner
                content
            }
            .background(OpsekColors.background)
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

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            SidebarLogoButton {
                openURL(URL(string: "https://www.opsek.io/")!)
            }
            .padding(.horizontal, OpsekSpacing.md)
            .padding(.top, OpsekSpacing.lg)
            .padding(.bottom, OpsekSpacing.md)

            List(selection: $selection) {
                ForEach(SidebarSection.allCases, id: \.self) { section in
                    Label {
                        Text(section.localizedTitle)
                            .font(OpsekTypography.labelMedium)
                    } icon: {
                        Image(systemName: section.systemImage)
                    }
                    .tag(section)
                }
            }
            .listStyle(.sidebar)
        }
        .tint(OpsekColors.accent)
        .navigationTitle("")
        .frame(minWidth: 260)
    }

    // MARK: - Detail content

    @ViewBuilder
    private var content: some View {
        switch selection {
        case .dashboard:
            DashboardView(viewModel: makeDashboardViewModel())
        case .modules:
            ModulesView(viewModel: makeModulesViewModel())
        case .snapshots:
            SnapshotsView(viewModel: makeSnapshotsViewModel())
        case .mdm:
            MDMView(viewModel: makeMDMViewModel())
        case .settings:
            SettingsView(
                viewModel: SettingsViewModel(
                    store: appState.container.settingsStore,
                    initialSettings: appState.settings
                ),
                aboutViewModel: AboutSettingsViewModel(
                    checkForUpdates: appState.container.checkForUpdates,
                    installedVersion: appState.container.installedVersion,
                    buildNumber: appState.container.buildNumber
                )
            )
        }
    }

    private var placeholderContent: some View {
        VStack(spacing: OpsekSpacing.md) {
            Image(systemName: selection.systemImage)
                .font(.system(size: 48))
                .foregroundStyle(OpsekColors.accent.opacity(0.6))
            Text(selection.localizedTitle)
                .font(OpsekTypography.titleLarge)
                .foregroundStyle(OpsekColors.textPrimary)
            Text(String(localized: L.Root.Placeholder.title))
                .font(OpsekTypography.titleSmall)
                .foregroundStyle(OpsekColors.textSecondary)
            Text(String(localized: L.Root.Placeholder.body))
                .font(OpsekTypography.bodyMedium)
                .foregroundStyle(OpsekColors.textMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 480)
                .padding(.top, OpsekSpacing.sm)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(OpsekSpacing.xxl)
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
                        .font(OpsekTypography.labelMedium)
                        .foregroundStyle(OpsekColors.textPrimary)
                    Text(denials.map { String(localized: titleKey(for: $0.0)) }.joined(separator: " · "))
                        .font(OpsekTypography.caption)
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

    private func makeDashboardViewModel() -> DashboardViewModel {
        let vm = DashboardViewModel(
            runAudit: appState.container.runSecurityAudit,
            applyHardening: appState.container.applyHardening,
            backupService: appState.container.backupService,
            settingsStore: appState.container.settingsStore
        )
        return vm
    }

    private func makeOnboardingViewModel() -> OnboardingViewModel {
        OnboardingViewModel(
            checkPermissions: appState.container.checkPermissions,
            runAudit: appState.container.runSecurityAudit,
            settingsStore: appState.container.settingsStore
        )
    }

    private func makeModulesViewModel() -> ModulesViewModel {
        ModulesViewModel(
            applyCustom: appState.container.applyCustomModules,
            backupService: appState.container.backupService,
            settingsStore: appState.container.settingsStore
        )
    }

    private func makeSnapshotsViewModel() -> SnapshotsViewModel {
        SnapshotsViewModel(
            listSnapshots: appState.container.listSnapshots,
            restoreSnapshot: appState.container.restoreSnapshot,
            purgeOldSnapshots: appState.container.purgeOldSnapshots,
            settingsStore: appState.container.settingsStore
        )
    }

    private func makeMDMViewModel() -> MDMViewModel {
        MDMViewModel(generateProfile: appState.container.generateMDMProfile)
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

/// Sidebar brand button. Renders the OPSEK lockup at a sidebar-prominent
/// size and surfaces a subtle hover affordance (rounded fill + tiny
/// external-link glyph) so users understand it's clickable without the
/// chrome of a stock button.
private struct SidebarLogoButton: View {
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: OpsekSpacing.xs) {
                OpsekLogo(
                    height: 96,
                    accessibilityHint: "Open opsek.io"
                )
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(OpsekColors.textMuted)
                    .opacity(isHovering ? 1 : 0)
                    .offset(y: -28)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, OpsekSpacing.sm)
            .padding(.vertical, OpsekSpacing.xs)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                    .fill(OpsekColors.surface)
                    .opacity(isHovering ? 1 : 0)
            )
            .animation(.easeOut(duration: 0.15), value: isHovering)
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("Visit opsek.io")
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
