#if DEBUG
import SwiftUI
import Domain

/// Developer-only menu inserted into the menu bar in Debug builds.
/// Lets you re-trigger onboarding or wipe all persisted settings without
/// having to drop to the terminal between builds. Compiled out in
/// Release so end users never see it.
struct DebugCommands: Commands {
    @ObservedObject var appState: AppState

    var body: some Commands {
        CommandMenu("Debug") {
            Button("Re-show onboarding") {
                Task { @MainActor in
                    var next = appState.settings
                    next.hasCompletedOnboarding = false
                    try? await appState.container.settingsStore.save(next)
                }
            }
            .keyboardShortcut("o", modifiers: [.command, .shift, .option])

            Button("Reset all settings to default") {
                Task { @MainActor in
                    try? await appState.container.settingsStore.save(.default)
                }
            }
            .keyboardShortcut("r", modifiers: [.command, .shift, .option])

            Divider()

            Button("Print settings to console") {
                print("[DEBUG] AppSettings = \(appState.settings)")
            }
        }
    }
}
#endif
