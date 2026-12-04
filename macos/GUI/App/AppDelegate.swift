import AppKit

/// Hosts the menu bar status item. The actual controller is installed by
/// `OpsekHardeningApp` once it has built the `AppState`, since the menu bar
/// needs access to the app-wide observable state.
final class AppDelegate: NSObject, NSApplicationDelegate {
    var menuBarController: MenuBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The controller is attached from SwiftUI's @main lifecycle once
        // AppState is ready. Keep this hook empty so the app starts
        // immediately and the controller is wired without race conditions.
    }

    // Quit the app when its window is closed instead of leaving it running in
    // the Dock and menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
