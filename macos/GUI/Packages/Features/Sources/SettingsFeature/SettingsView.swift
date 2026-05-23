import SwiftUI
import DesignSystem
import Localization

public struct SettingsView: View {
    @StateObject private var viewModel: SettingsViewModel

    public init(viewModel: SettingsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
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
        }
        .frame(minWidth: 620, minHeight: 460)
        .task {
            await viewModel.bootstrap()
        }
    }
}
