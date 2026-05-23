import AppKit

/// Phase 1 lifecycle hooks. Menu bar item and Phase 2 menu commands will be
/// wired here.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // No-op for Phase 1. Reserved for menu bar status item, dock menu
        // customisation and scheduled launchd registration.
    }
}
