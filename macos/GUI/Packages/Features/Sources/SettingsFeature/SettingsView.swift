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
        VStack(spacing: 0) {
            if let error = viewModel.lastPersistError {
                persistErrorBanner(message: error)
            }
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
        }
        .frame(minWidth: 620, minHeight: 460)
        .task {
            await viewModel.bootstrap()
        }
    }

    @ViewBuilder
    private func persistErrorBanner(message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(OpsekColors.danger)
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: L.Settings.PersistError.title))
                    .font(OpsekTypography.labelMedium)
                Text(message)
                    .font(OpsekTypography.caption)
                    .foregroundStyle(OpsekColors.textMuted)
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(OpsekColors.danger.opacity(0.15))
    }
}
