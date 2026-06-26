import SwiftUI
import Domain
import DesignSystem
import Localization

public struct GeneralSettingsTab: View {
    @ObservedObject var viewModel: SettingsViewModel

    public init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        Form {
            Section {
                Picker(selection: viewModel.language) {
                    ForEach(LanguageCode.allCases.filter(\.isAvailable), id: \.self) { code in
                        Text(code.displayName).tag(code)
                    }
                } label: {
                    Text(String(localized: L.Settings.General.language))
                }
                .pickerStyle(.menu)
            }

            Section {
                Picker(selection: viewModel.theme) {
                    Text(String(localized: L.Settings.General.ThemeOption.system)).tag(Theme.system)
                    Text(String(localized: L.Settings.General.ThemeOption.light)).tag(Theme.light)
                    Text(String(localized: L.Settings.General.ThemeOption.dark)).tag(Theme.dark)
                } label: {
                    Text(String(localized: L.Settings.General.theme))
                }
                .pickerStyle(.segmented)
            }

            Section {
                Toggle(isOn: viewModel.showInMenuBar) {
                    Text(String(localized: L.Settings.General.showInMenuBar))
                }
            }

            // Not localized, matching the onboarding feature's own copy. Lets a
            // user replay the first-run permission gate (the completion flag
            // otherwise survives reinstall in UserDefaults).
            Section {
                Button("Show onboarding again") {
                    viewModel.replayOnboarding()
                }
            } footer: {
                Text("Reopens the first-run setup, including the permissions gate.")
            }
        }
        .formStyle(.grouped)
        .padding(OpsekSpacing.lg)
        .background(OpsekColors.background)
    }
}
