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
                    ForEach(LanguageCode.allCases, id: \.self) { code in
                        HStack {
                            Text(code.displayName)
                            if !code.isAvailable {
                                Text(String(localized: L.Common.comingSoon))
                                    .font(OpsekTypography.labelSmall)
                                    .foregroundStyle(OpsekColors.textMuted)
                            }
                        }
                        .tag(code)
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
        }
        .formStyle(.grouped)
        .padding(OpsekSpacing.lg)
        .background(OpsekColors.background)
    }
}
