import SwiftUI
import AppKit
import Domain
import DesignSystem

@main
struct OSsSecurityApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView(appState: appState)
                .background(OpsekColors.background)
                // Only a minimum. An ideal/max here pinned the content size and,
                // with .contentMinSize below, fought AppKit's window zoom so
                // double-click on the title bar appeared to do nothing.
                .frame(minWidth: 940, minHeight: 600)
                .task {
                    await appState.bootstrap()
                    applyAppearance(for: appState.settings.theme)
                    if appDelegate.menuBarController == nil {
                        appDelegate.menuBarController = MenuBarController(appState: appState)
                    }
                }
                .onChange(of: appState.settings.theme) { newValue in
                    applyAppearance(for: newValue)
                }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unifiedCompact)
        // Launches at the calm clinical canvas (1100x720).
        .defaultSize(width: 1100, height: 720)
        // Free resize and standard double-click-to-zoom. `.automatic` lets AppKit
        // own the window geometry; the content's minWidth/minHeight still pins a
        // sensible floor (useful when the user scales up the system text size).
        .windowResizability(.automatic)
        .commands {
            #if DEBUG
            DebugCommands(appState: appState)
            #endif
        }
    }

    /// Drives the macOS appearance directly via AppKit instead of relying
    /// on SwiftUI's `.preferredColorScheme`. SwiftUI's modifier has a
    /// known issue on macOS where switching from a forced (.light or
    /// .dark) back to `nil` (follow system) does not reset the underlying
    /// NSWindow appearance. the window stays stuck on the previously
    /// forced theme. Setting `NSApp.appearance` directly is the only
    /// reliable way to honour the user's choice.
    private func applyAppearance(for theme: Theme) {
        switch theme {
        case .system:
            NSApp.appearance = nil
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}
