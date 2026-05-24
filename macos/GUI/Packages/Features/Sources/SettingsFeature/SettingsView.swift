import SwiftUI
import DesignSystem
import Localization

public struct SettingsView: View {
    @StateObject private var viewModel: SettingsViewModel
    private let aboutViewModel: AboutSettingsViewModel?

    public init(viewModel: SettingsViewModel, aboutViewModel: AboutSettingsViewModel? = nil) {
        _viewModel = StateObject(wrappedValue: viewModel)
        self.aboutViewModel = aboutViewModel
    }

    public var body: some View {
        TabView {
            GeneralSettingsTab(viewModel: viewModel)
                .tabItem {
                    Label(String(localized: L.Settings.Tabs.general), systemImage: "gear")
                }
            BehaviorSettingsTab(viewModel: viewModel)
                .tabItem {
                    Label(String(localized: L.Settings.Tabs.behavior), systemImage: "slider.horizontal.3")
                }
            PlaceholderSettingsTab()
                .tabItem {
                    Label(String(localized: L.Settings.Tabs.logsBackups), systemImage: "doc.text")
                }
            PlaceholderSettingsTab()
                .tabItem {
                    Label(String(localized: L.Settings.Tabs.privacy), systemImage: "hand.raised")
                }
            PlaceholderSettingsTab()
                .tabItem {
                    Label(String(localized: L.Settings.Tabs.advanced), systemImage: "terminal")
                }
            if let aboutViewModel {
                AboutSettingsTab(viewModel: aboutViewModel)
                    .tabItem {
                        Label(String(localized: L.Settings.Tabs.about), systemImage: "info.circle")
                    }
            }
        }
        .frame(minWidth: 620, minHeight: 460)
        .task {
            await viewModel.bootstrap()
        }
    }
}
