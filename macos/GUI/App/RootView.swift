import SwiftUI
import Domain
import DesignSystem
import Localization
import SharedFeatureUI
import SettingsFeature
import DashboardFeature
import ModulesFeature
import SnapshotsFeature
import MDMFeature

struct RootView: View {
    @ObservedObject var appState: AppState
    @State private var selection: SidebarSection = .dashboard
    @State private var permissionReview: PermissionReview?

    var body: some View {
        GeometryReader { geo in
            let scale = OpsekUIScale.scale(for: geo.size)
            HStack(spacing: 0) {
                ChromeRail(
                    selection: $selection,
                    reference: appState.aboutViewModel.buildReference
                ) {
                    openURL(URL(string: "https://www.opsek.io/")!)
                }

                VStack(spacing: 0) {
                    if let review = PermissionReview(statuses: appState.permissionStatuses) {
                        PermissionBanner(review: review, onReview: { permissionReview = review }, onOpenSettings: openURL)
                    }
                    Text(selection.introduction)
                        .opsekFont(.bodyMedium)
                        .foregroundStyle(OpsekColors.t65)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, OpsekSpacing.xl)
                        .padding(.top, OpsekSpacing.md)
                    content
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(OpsekColors.background)
                .opsekModalHost()
            }
            .environment(\.opsekUIScale, scale)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            guard appState.isReady else { return }
            Task { await appState.refreshPermissions() }
        }
        .sheet(item: $permissionReview) { review in
            LockedFeatureSheet(
                title: String(localized: review.title),
                denials: review.denials,
                onDismiss: { permissionReview = nil },
                onOpenSettings: { url in
                    permissionReview = nil
                    openURL(url)
                }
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

    // MARK: - Helpers

    private func openURL(_ url: URL) {
        NSWorkspace.shared.open(url)
    }
}

// MARK: - Chrome rail

/// The navigation rail stays dark in both themes.
private struct ChromeRail: View {
    @Binding var selection: SidebarSection
    let reference: BuildReference
    let onOpenSite: () -> Void

    @Environment(\.opsekUIScale) private var uiScale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onOpenSite) {
                Image("OpsekLogoOnDark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 88 * uiScale)
                    .accessibilityLabel(Text("Opsek"))
                    .accessibilityHint(Text(String(localized: L.Root.openOpsek)))
            }
            .buttonStyle(.plain)
            .padding(.leading, 6)
            .help(String(localized: L.Root.visitOpsek))

            // Handoff eyebrow. The tracking is .24em of the 9pt size.
            Text(String(localized: L.Root.deviceHardening))
                .font(.custom("JetBrainsMono-Medium", size: 9 * uiScale))
                .tracking(2.16 * uiScale)
                .textCase(.uppercase)
                .foregroundStyle(OpsekColors.textOnChromeMuted)
                .padding(.top, OpsekSpacing.xs)
                .padding(.leading, 7)
                .padding(.bottom, 18)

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

            Spacer(minLength: OpsekSpacing.md)
            VersionButton(reference: reference)
        }
        .padding(.horizontal, OpsekSpacing.md)
        .padding(.top, 20)
        .padding(.bottom, 14)
        .frame(width: OpsekChrome.railWidth * uiScale)
        .frame(maxHeight: .infinity)
        .opsekRailBackground()
    }
}

private struct RailButton: View {
    let title: String
    let systemImage: String
    let isActive: Bool
    let action: () -> Void

    @State private var isHovering = false
    @Environment(\.opsekUIScale) private var uiScale

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9 * uiScale) {
                Image(systemName: systemImage)
                    .opsekFont(OpsekFontStyle(size: 16, weight: .medium, relativeTo: .body, usesSystemFont: true))
                    .frame(width: 20 * uiScale)
                Text(title)
                    .opsekFont(.labelSmall)
                Spacer(minLength: 0)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 11)
            .frame(minHeight: 35 * uiScale)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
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

    var introduction: LocalizedStringResource {
        switch self {
        case .dashboard: return L.Root.introDashboard
        case .modules: return L.Root.introModules
        case .snapshots: return L.Root.introSnapshots
        case .mdm: return L.Root.introMDM
        case .settings: return L.Root.introSettings
        }
    }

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

