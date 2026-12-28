import SwiftUI
import AppKit
import Domain
import DesignSystem

@main
struct OpsekHardeningApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var appState = AppState()

    init() {
        // Inter / JetBrains Mono must be live before the first view renders:
        // every `.opsekFont` resolves to a bundled font via `Font.custom`.
        OpsekFontLoader.registerBundledFonts()
    }

    var body: some Scene {
        WindowGroup {
            RootView(appState: appState)
                .background(OpsekColors.background)
                .background(WindowZoom())
                .toolbarBackground(.visible, for: .windowToolbar)
                // Minimum only. An ideal/max here pins the content size and,
                // together with .windowResizability below, fights AppKit's
                // window zoom so double-click on the title bar does nothing.
                // The height floor keeps the Dashboard's fixed board fully
                // visible: hero band plus the results card's minimum
                // viewport must fit, since that screen never page-scrolls.
                .frame(minWidth: 1000, minHeight: 660)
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
        // Launches at the design handoff's canvas size. At this size every
        // dimension renders at the handoff's exact values. The live window
        // zoom applies only above it.
        .defaultSize(width: OpsekUIScale.baseWindowSize.width, height: OpsekUIScale.baseWindowSize.height)
        // Free resize and standard double-click-to-zoom. `.automatic` lets
        // AppKit own the window geometry. The content's `minWidth` and
        // `minHeight` keep a floor, which matters when the user scales up the
        // system text size.
        .windowResizability(.automatic)
        #if DEBUG
        .commands {
            DebugCommands(appState: appState)
        }
        #endif
    }

    /// Drives the macOS appearance directly through AppKit instead of
    /// SwiftUI's `.preferredColorScheme`. On macOS, switching that modifier
    /// from a forced `.light` or `.dark` back to `nil` (follow system) does
    /// not reset the underlying `NSWindow` appearance. The window stays on
    /// the forced theme. Setting `NSApp.appearance` directly is the only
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
