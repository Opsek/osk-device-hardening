import SwiftUI
import Domain
import DesignSystem
import Localization

public struct BehaviorSettingsTab: View {
    @ObservedObject var viewModel: SettingsViewModel

    public init(viewModel: SettingsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        Form {
            Section {
                Toggle(isOn: viewModel.backupAskBeforeApply) {
                    VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                        Text(String(localized: L.Settings.Behavior.Backup.askToggle))
                        Text(String(localized: L.Settings.Behavior.Backup.askToggleHelp))
                            .font(OpsekTypography.caption)
                            .foregroundStyle(OpsekColors.textSecondary)
                    }
                }

                Picker(selection: viewModel.backupDefaultBehavior) {
                    Text(String(localized: L.Settings.Behavior.Backup.defaultCreate))
                        .tag(BackupBehavior.createSnapshot)
                    Text(String(localized: L.Settings.Behavior.Backup.defaultSkip))
                        .tag(BackupBehavior.skipSnapshot)
                } label: {
                    Text(String(localized: L.Settings.Behavior.Backup.defaultBehavior))
                }
                .pickerStyle(.menu)
                .disabled(viewModel.settings.backupAskBeforeApply)

                Button(String(localized: L.Settings.Behavior.Backup.reset)) {
                    viewModel.resetBackupPreferences()
                }
                .buttonStyle(.plain)
                .foregroundStyle(OpsekColors.accent)
            } header: {
                Text(String(localized: L.Settings.Behavior.Backup.section))
            }

            Section {
                Toggle(
                    String(localized: L.Settings.Behavior.Apply.dryRunToggle),
                    isOn: viewModel.defaultToDryRun
                )
                Toggle(
                    String(localized: L.Settings.Behavior.Apply.confirmParanoid),
                    isOn: viewModel.confirmParanoidMode
                )
            } header: {
                Text(String(localized: L.Settings.Behavior.Apply.section))
            }
        }
        .formStyle(.grouped)
        .padding(OpsekSpacing.lg)
        .background(OpsekColors.background)
    }
}
