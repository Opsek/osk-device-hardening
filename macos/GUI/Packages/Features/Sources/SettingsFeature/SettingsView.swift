import SwiftUI
import AppKit
import Domain
import DesignSystem
import Localization

/// Settings, prototype layout: one scrolling page of kicker-labelled
/// section cards (General, Hardening behavior, Updates, About) closed by
/// the ink "We protect" banner. The old tab bar is gone; every control
/// keeps its function.
public struct SettingsView: View {
    @StateObject private var viewModel: SettingsViewModel
    @StateObject private var aboutViewModel: AboutSettingsViewModel

    private let hasAbout: Bool

    public init(viewModel: SettingsViewModel, aboutViewModel: AboutSettingsViewModel? = nil) {
        _viewModel = StateObject(wrappedValue: viewModel)
        // A StateObject needs a concrete instance; fall back to an inert VM
        // when the caller has no update checker wired (previews, tests).
        hasAbout = aboutViewModel != nil
        _aboutViewModel = StateObject(wrappedValue: aboutViewModel ?? AboutSettingsViewModel(
            checkForUpdates: CheckForUpdatesUseCase(
                updater: UnavailableUpdater(),
                installedVersionProvider: { "0.0.0" }
            ),
            installedVersion: "0.0.0",
            buildNumber: "0"
        ))
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OpsekSpacing.xl) {
                if let error = viewModel.lastPersistError {
                    persistErrorBanner(message: error)
                }

                section(title: "General") { generalCard }
                section(title: "Hardening behavior") { behaviorCard }
                if hasAbout {
                    section(title: "Updates") { updatesCard }
                }
                section(title: "About") { aboutCard }

                weProtectBanner
            }
            .padding(OpsekSpacing.xl)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OpsekColors.background)
        .task {
            await viewModel.bootstrap()
        }
    }

    // MARK: - Section scaffolding

    private func section<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: OpsekSpacing.sm) {
            Text(title)
                .kicker()
                .foregroundStyle(OpsekColors.textMuted)
            content()
        }
    }

    private var cardShape: some View {
        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
            .fill(OpsekColors.surfaceElevated)
            .overlay(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                    .stroke(OpsekColors.border, lineWidth: 1)
            )
    }

    private var rowDivider: some View {
        Rectangle().fill(OpsekColors.divider).frame(height: 1)
    }

    private func settingRow<Trailing: View>(
        _ title: String,
        subtitle: String? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: OpsekSpacing.lg) {
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text(title)
                    .opsekFont(.labelSmall)
                    .foregroundStyle(OpsekColors.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .opsekFont(.caption)
                        .foregroundStyle(OpsekColors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            trailing()
        }
        .padding(.horizontal, OpsekSpacing.lg)
        .padding(.vertical, OpsekSpacing.md)
    }

    // MARK: - General

    private var generalCard: some View {
        VStack(spacing: 0) {
            settingRow(String(localized: L.Settings.General.language)) {
                Picker("", selection: viewModel.language) {
                    ForEach(LanguageCode.allCases.filter(\.isAvailable), id: \.self) { code in
                        Text(code.displayName).tag(code)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 170)
            }
            rowDivider
            settingRow(String(localized: L.Settings.General.theme)) {
                Picker("", selection: viewModel.theme) {
                    Text(String(localized: L.Settings.General.ThemeOption.system)).tag(Theme.system)
                    Text(String(localized: L.Settings.General.ThemeOption.light)).tag(Theme.light)
                    Text(String(localized: L.Settings.General.ThemeOption.dark)).tag(Theme.dark)
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 170)
            }
            rowDivider
            settingRow(String(localized: L.Settings.General.showInMenuBar)) {
                Toggle("", isOn: viewModel.showInMenuBar)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(OpsekColors.accent)
            }
            rowDivider
            settingRow(
                "Onboarding",
                subtitle: "Opens the first-run setup again, with the permissions steps."
            ) {
                SecondaryButton("Show onboarding again") {
                    viewModel.replayOnboarding()
                }
            }
        }
        .background(cardShape)
    }

    // MARK: - Hardening behavior

    private var behaviorCard: some View {
        VStack(spacing: 0) {
            settingRow(
                String(localized: L.Settings.Behavior.Backup.askToggle),
                subtitle: String(localized: L.Settings.Behavior.Backup.askToggleHelp)
            ) {
                Toggle("", isOn: viewModel.backupAskBeforeApply)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(OpsekColors.accent)
            }
            rowDivider
            settingRow(String(localized: L.Settings.Behavior.Backup.defaultBehavior)) {
                Picker("", selection: viewModel.backupDefaultBehavior) {
                    Text(String(localized: L.Settings.Behavior.Backup.defaultCreate))
                        .tag(BackupBehavior.createSnapshot)
                    Text(String(localized: L.Settings.Behavior.Backup.defaultSkip))
                        .tag(BackupBehavior.skipSnapshot)
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 220)
                .disabled(viewModel.settings.backupAskBeforeApply)
            }
            rowDivider
            settingRow(String(localized: L.Settings.Behavior.Apply.dryRunToggle)) {
                Toggle("", isOn: viewModel.defaultToDryRun)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(OpsekColors.accent)
            }
            rowDivider
            settingRow(String(localized: L.Settings.Behavior.Apply.confirmParanoid)) {
                Toggle("", isOn: viewModel.confirmParanoidMode)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(OpsekColors.accent)
            }
            rowDivider
            settingRow(String(localized: L.Settings.Behavior.Backup.reset)) {
                SecondaryButton("Reset") {
                    viewModel.resetBackupPreferences()
                }
            }
        }
        .background(cardShape)
    }

    // MARK: - Updates

    private var updatesCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: OpsekSpacing.md) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.title3)
                    .foregroundStyle(OpsekColors.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                    Text("macOS hardening")
                        .opsekFont(.labelSmall)
                        .foregroundStyle(OpsekColors.textPrimary)
                    Text("Version \(aboutViewModel.installedVersion) (\(aboutViewModel.buildNumber))")
                        .opsekFont(.monoSmall)
                        .foregroundStyle(OpsekColors.textMuted)
                }
                Spacer()
                SecondaryButton(aboutViewModel.isChecking ? "Checking" : "Check for updates") {
                    Task { await aboutViewModel.checkForUpdates() }
                }
                .disabled(aboutViewModel.isChecking)
            }
            .padding(.horizontal, OpsekSpacing.lg)
            .padding(.vertical, OpsekSpacing.md)

            if let result = aboutViewModel.lastResult {
                rowDivider
                updateResultRow(result)
            }
            if let error = aboutViewModel.lastError {
                rowDivider
                Text(error)
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.danger)
                    .padding(.horizontal, OpsekSpacing.lg)
                    .padding(.vertical, OpsekSpacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(cardShape)
    }

    @ViewBuilder
    private func updateResultRow(_ result: UpdateCheckResult) -> some View {
        HStack(spacing: OpsekSpacing.sm) {
            if result.isUpdateAvailable {
                Image(systemName: "arrow.down.circle")
                    .foregroundStyle(OpsekColors.accent)
                    .accessibilityHidden(true)
                Text("New version \(result.latest.version) available.")
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.textPrimary)
                Spacer()
                if let asset = result.latest.assetURL {
                    PrimaryButton("Download .dmg") { NSWorkspace.shared.open(asset) }
                } else {
                    SecondaryButton("Open release page") { NSWorkspace.shared.open(result.latest.pageURL) }
                }
            } else {
                Image(systemName: "checkmark.seal")
                    .foregroundStyle(OpsekColors.success)
                    .accessibilityHidden(true)
                Text("You're up to date (\(result.latest.version)).")
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.textSecondary)
                Spacer()
            }
        }
        .padding(.horizontal, OpsekSpacing.lg)
        .padding(.vertical, OpsekSpacing.md)
    }

    // MARK: - About

    private var aboutCard: some View {
        HStack(spacing: 0) {
            aboutLink("Audits", systemImage: "doc.text.magnifyingglass", url: "https://github.com/Opsek/OSs-security")
            aboutDivider
            aboutLink("Privacy", systemImage: "shield.lefthalf.filled", url: "https://www.opsek.io/")
            aboutDivider
            aboutLink("GitHub", systemImage: "chevron.left.forwardslash.chevron.right", url: "https://github.com/Opsek/OSs-security")
        }
        .padding(OpsekSpacing.sm)
        .background(cardShape)
        .help("Audit PDFs ship in the repository root. The app never sends telemetry; it only reaches the network when you check for updates.")
    }

    private var aboutDivider: some View {
        Rectangle()
            .fill(OpsekColors.border)
            .frame(width: 1, height: 20)
    }

    private func aboutLink(_ title: String, systemImage: String, url: String) -> some View {
        Button {
            if let destination = URL(string: url) {
                NSWorkspace.shared.open(destination)
            }
        } label: {
            HStack(spacing: OpsekSpacing.sm) {
                Image(systemName: systemImage)
                    .opsekFont(.iconSmall)
                Text(title)
                    .opsekFont(.labelSmall)
            }
            .foregroundStyle(OpsekColors.textSecondary)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Open \(title)"))
    }

    // MARK: - We protect

    private var weProtectBanner: some View {
        HStack(spacing: OpsekSpacing.md) {
            OpsekMark(size: 24)
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text("We protect")
                    .opsekFont(.labelSmall)
                    .foregroundStyle(OpsekColors.textOnChrome)
                Text("Founders, Companies, Employees, Users, Investors and HNWI.")
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.textOnChromeSecondary)
            }
            Spacer()
            PrimaryButton("opsek.io") {
                NSWorkspace.shared.open(URL(string: "https://www.opsek.io/")!)
            }
        }
        .padding(OpsekSpacing.lg)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.large, style: .continuous)
                .fill(OpsekColors.chromeTop)
        )
    }

    // MARK: - Persist error

    @ViewBuilder
    private func persistErrorBanner(message: String) -> some View {
        HStack(spacing: OpsekSpacing.sm) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(OpsekColors.danger)
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text(String(localized: L.Settings.PersistError.title))
                    .opsekFont(.labelMedium)
                Text(message)
                    .opsekFont(.caption)
                    .foregroundStyle(OpsekColors.textPrimary)
            }
            Spacer()
        }
        .padding(OpsekSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.medium, style: .continuous)
                .fill(OpsekColors.danger.opacity(0.12))
        )
        .accessibilityHint(Text("Settings failed to save"))
    }
}

/// Inert updater for previews/tests when no real service is injected.
private struct UnavailableUpdater: UpdateChecking {
    func fetchLatest() async throws -> AppRelease {
        throw UpdateCheckError.noPublishedRelease
    }
}
