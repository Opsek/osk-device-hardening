import SwiftUI
import Domain
import DesignSystem

@main
struct OSsSecurityApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView(appState: appState)
                .preferredColorScheme(colorScheme(for: appState.settings.theme))
                .background(OpsekColors.background)
                .frame(minWidth: 980, minHeight: 640)
                .task {
                    await appState.bootstrap()
                    if appDelegate.menuBarController == nil {
                        appDelegate.menuBarController = MenuBarController(appState: appState)
                    }
                }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unifiedCompact)
    }

    private func colorScheme(for theme: Theme) -> ColorScheme? {
        switch theme {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}
