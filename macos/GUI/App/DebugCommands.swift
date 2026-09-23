#if DEBUG
import SwiftUI
import Domain

/// Developer-only menu inserted into the menu bar in Debug builds.
/// Compiled out in Release so end users never see it.
struct DebugCommands: Commands {
    @ObservedObject var appState: AppState

    var body: some Commands {
        CommandMenu("Debug") {
            Button("Reset all settings to default") {
                Task { @MainActor in
                    try? await appState.container.settingsStore.save(.default)
                }
            }
            .keyboardShortcut("r", modifiers: [.command, .shift, .option])

            Button("Print settings to console") {
                print("[DEBUG] AppSettings = \(appState.settings)")
            }
        }
    }
}
#endif
