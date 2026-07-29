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
                // Minimum only. An ideal/max here pins the content size and,
                // together with .windowResizability below, fights AppKit's
                // window zoom so double-click on the title bar does nothing.
                .frame(minWidth: 1000, minHeight: 640)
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
        // Launches at the calm clinical canvas. Sized so the status board
        // breathes: score card, bento and findings table all readable
        // without feeling cramped.
        .defaultSize(width: 1240, height: 820)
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

    /// Drives the macOS appearance directly via AppKit instead of
    /// SwiftUI's `.preferredColorScheme`. That modifier has a known issue
    /// on macOS where switching from a forced (.light or .dark) back to
    /// `nil` (follow system) does not reset the underlying NSWindow
    /// appearance, leaving the window stuck on the forced theme. Setting
    /// `NSApp.appearance` directly is the only reliable way to honour the
    /// user's choice.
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
