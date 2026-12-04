import SwiftUI
import AppKit
import Domain
import DesignSystem
import Localization

/// Settings, design-handoff layout: one scrolling page of eyebrow-labelled
/// section cards (General, Updates, About) closed by the ink "We protect"
/// banner. Hardening behavior preferences are not exposed here; the apply
/// flows prompt for them when needed.
public struct SettingsView: View {
    @StateObject private var viewModel: SettingsViewModel
    @StateObject private var aboutViewModel: AboutSettingsViewModel

    private let hasAbout: Bool
    @Environment(\.opsekUIScale) private var uiScale

    /// Select value: handoff 13pt medium, between the row label's semibold
    /// and body text. No dedicated token exists in `OpsekFontStyle`.
    private static let selectValueFont = OpsekFontStyle(size: 13, weight: .medium, relativeTo: .callout)
    /// "We protect" body: handoff 12pt regular on the ink card.
    private static let weProtectBodyFont = OpsekFontStyle(size: 12, weight: .regular, relativeTo: .body)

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
            VStack(alignment: .leading, spacing: 22) {
                if let error = viewModel.lastPersistError {
                    persistErrorBanner(message: error)
                }

                section(title: String(localized: L.Settings.Tabs.general)) { generalCard }
                if hasAbout {
                    section(title: String(localized: L.Settings.Tabs.updates)) { updatesCard }
                }
                section(title: String(localized: L.Settings.Tabs.about)) { aboutCard }

                weProtectBanner
            }
            // Full-width cards, like every other screen of the prototype.
            .padding(OpsekSpacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .opsekOverlayScrollers()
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
        VStack(alignment: .leading, spacing: 9) {
            // Handoff eyebrow: mono 9.5, uppercase, .16em tracking.
            Text(title)
                .opsekFont(.kicker)
                .textCase(.uppercase)
                .tracking(1.52 * uiScale)
                .foregroundStyle(OpsekColors.t55)
            content()
        }
    }

    private var cardShape: some View {
        RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
            .fill(OpsekColors.surfaceElevated)
            .overlay(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                    .stroke(OpsekColors.line10, lineWidth: 1)
            )
    }

    /// Full-width row separator (handoff: 1px `line07`, no inset).
    private var rowDivider: some View {
        Rectangle().fill(OpsekColors.line07).frame(height: 1)
    }

    /// Handoff settings row: 13/600 label, optional 11.5 `t55` subtext,
    /// padding 14×17.
    private func settingRow<Trailing: View>(
        _ title: String,
        subtitle: String? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text(title)
                    .opsekFont(.labelMedium)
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
        .padding(.horizontal, 17)
        .padding(.vertical, 14)
    }

    // MARK: - Select

    private struct SelectOption<Value: Hashable>: Hashable {
        let value: Value
        let label: String
    }

    /// Handoff select: 170×30 field on `card2`, radius 9, 13pt value,
    /// chevron on the trailing edge. Backed by a `Menu` (the native Picker
    /// popup bezel cannot be restyled to this shape).
    private func settingsSelect<Value: Hashable>(
        _ options: [SelectOption<Value>],
        selection: Binding<Value>
    ) -> some View {
        Menu {
            ForEach(options, id: \.value) { option in
                Button {
                    selection.wrappedValue = option.value
                } label: {
                    if option.value == selection.wrappedValue {
                        Label(option.label, systemImage: "checkmark")
                    } else {
                        Text(option.label)
                    }
                }
            }
        } label: {
            HStack(spacing: OpsekSpacing.sm) {
                Text(options.first(where: { $0.value == selection.wrappedValue })?.label ?? "")
                    .opsekFont(Self.selectValueFont)
                    .foregroundStyle(OpsekColors.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: OpsekSpacing.xs)
                Image(systemName: "chevron.up.chevron.down")
                    .opsekFont(.iconXSmall)
                    .foregroundStyle(OpsekColors.textMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 10)
            .frame(width: 170 * uiScale, height: 30)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.input, style: .continuous)
                    .fill(OpsekColors.card2)
            )
            .contentShape(RoundedRectangle(cornerRadius: OpsekSpacing.Radius.input, style: .continuous))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
    }

    // MARK: - General

    private var generalCard: some View {
        VStack(spacing: 0) {
            settingRow(String(localized: L.Settings.General.language)) {
                settingsSelect(
                    LanguageCode.allCases.filter(\.isAvailable).map {
                        SelectOption(value: $0, label: $0.displayName)
                    },
                    selection: viewModel.language
                )
            }
            rowDivider
            settingRow(String(localized: L.Settings.General.theme)) {
                settingsSelect(
                    [
                        SelectOption(value: Theme.system, label: String(localized: L.Settings.General.ThemeOption.system)),
                        SelectOption(value: Theme.light, label: String(localized: L.Settings.General.ThemeOption.light)),
                        SelectOption(value: Theme.dark, label: String(localized: L.Settings.General.ThemeOption.dark))
                    ],
                    selection: viewModel.theme
                )
            }
            rowDivider
            settingRow(String(localized: L.Settings.General.showInMenuBar)) {
                Toggle("", isOn: viewModel.showInMenuBar)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .tint(OpsekColors.accent)
            }
        }
        .background(cardShape)
    }

    // MARK: - Updates

    private var updatesCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 13) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 20 * uiScale))
                    .foregroundStyle(OpsekColors.accent)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                    Text(String(localized: L.Settings.Updates.productName))
                        .opsekFont(.labelMedium)
                        .foregroundStyle(OpsekColors.textPrimary)
                    versionLine
                }
                Spacer()
                SecondaryButton(
                    aboutViewModel.isChecking
                        ? String(localized: L.Settings.Updates.checking)
                        : String(localized: L.Settings.Updates.check),
                    size: .sm
                ) {
                    Task { await aboutViewModel.checkForUpdates() }
                }
                .disabled(aboutViewModel.isChecking)
            }
            .padding(.horizontal, 17)
            .padding(.vertical, 14)

            if let result = aboutViewModel.lastResult {
                rowDivider
                updateResultRow(result)
                if result.isUpdateAvailable {
                    downloadStatusRow()
                }
            }
            if let error = aboutViewModel.lastError {
                rowDivider
                Text(error)
                    .opsekFont(.bodyMedium)
                    .foregroundStyle(OpsekColors.danger)
                    .padding(.horizontal, 17)
                    .padding(.vertical, OpsekSpacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(cardShape)
    }

    /// Mono version line. When the build number looks like a git short
    /// hash it becomes an accent-colored link to the commit on GitHub.
    @ViewBuilder
    private var versionLine: some View {
        if let commitURL = aboutViewModel.buildCommitURL {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(L.Settings.Updates.versionOpenParen(version: aboutViewModel.installedVersion))
                    .foregroundStyle(OpsekColors.textMuted)
                Button {
                    NSWorkspace.shared.open(commitURL)
                } label: {
                    Text(aboutViewModel.buildNumber)
                        .foregroundStyle(OpsekColors.accent)
                }
                .buttonStyle(.plain)
                .focusable(false)
                .accessibilityLabel(Text(L.Settings.Updates.openCommit(aboutViewModel.buildNumber)))
                Text(String(localized: L.Settings.Updates.versionCloseParen))
                    .foregroundStyle(OpsekColors.textMuted)
            }
            .opsekFont(.monoSmall)
        } else {
            Text(L.Settings.Updates.version(
                version: aboutViewModel.installedVersion,
                build: aboutViewModel.buildNumber
            ))
                .opsekFont(.monoSmall)
                .foregroundStyle(OpsekColors.textMuted)
        }
    }

    /// Update-check outcome, handoff result row: border-top `line07`,
    /// padding 12×17, 12.5pt message (success green when current).
    @ViewBuilder
    private func updateResultRow(_ result: UpdateCheckResult) -> some View {
        HStack(spacing: OpsekSpacing.sm) {
            if result.isUpdateAvailable {
                Image(systemName: "arrow.down.circle")
                    .foregroundStyle(OpsekColors.accent)
                    .accessibilityHidden(true)
                Text(L.Settings.Updates.newVersion(result.latest.version))
                    .opsekFont(.bodyMedium)
                    .foregroundStyle(OpsekColors.textPrimary)
                Spacer()
                // The app downloads and verifies the installer itself and opens
                // only the verified local file, never the feed's URL. A release
                // with no signed installer is refused with a message, never a link.
                PrimaryButton(
                    aboutViewModel.isDownloading
                        ? String(localized: L.Settings.Updates.verifying)
                        : String(localized: L.Settings.Updates.downloadVerify),
                    size: .sm
                ) {
                    Task {
                        if let file = await aboutViewModel.downloadVerified(result.latest) {
                            NSWorkspace.shared.open(file)
                        }
                    }
                }
                .disabled(aboutViewModel.isDownloading)
            } else {
                Image(systemName: "checkmark.seal")
                    .foregroundStyle(OpsekColors.success)
                    .accessibilityHidden(true)
                Text(L.Settings.Updates.current(result.latest.version))
                    .opsekFont(.bodyMedium)
                    .foregroundStyle(OpsekColors.success)
                Spacer()
            }
        }
        .padding(.horizontal, 17)
        .padding(.vertical, OpsekSpacing.md)
    }

    /// Outcome of "Download and verify". A blocked release (unsigned or
    /// tampered) is a danger line with no way forward from the app.
    @ViewBuilder
    private func downloadStatusRow() -> some View {
        if let file = aboutViewModel.verifiedFile {
            rowDivider
            Text(L.Settings.Updates.verifiedSaved(file.path))
                .opsekFont(.bodyMedium)
                .foregroundStyle(OpsekColors.success)
                .padding(.horizontal, 17)
                .padding(.vertical, OpsekSpacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if let failure = aboutViewModel.downloadFailure {
            rowDivider
            Text(Self.message(for: failure))
                .opsekFont(.bodyMedium)
                .foregroundStyle(failure.isTamperSignal ? OpsekColors.danger : OpsekColors.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 17)
                .padding(.vertical, OpsekSpacing.md)
        }
    }

    private static func message(for failure: UpdateDownloadError) -> String {
        switch failure {
        case .verificationNotConfigured:
            return String(localized: L.Settings.Updates.notConfigured)
        case .unsignedRelease:
            return String(localized: L.Settings.Updates.unsigned)
        case .badSignature:
            return String(localized: L.Settings.Updates.badSignature)
        case .assetNotListed:
            return String(localized: L.Settings.Updates.assetNotListed)
        case .checksumMismatch:
            return String(localized: L.Settings.Updates.checksumMismatch)
        case .network(let message), .fileSystem(let message):
            return String(localized: L.Settings.Updates.downloadFailed(message))
        }
    }

    // MARK: - About

    private var aboutCard: some View {
        HStack(spacing: 0) {
            AboutLinkButton(
                title: String(localized: L.Settings.About.audits),
                systemImage: "globe",
                url: "https://github.com/Opsek/opsek-hardening/tree/main/audits"
            )
            aboutDivider
            AboutLinkButton(
                title: String(localized: L.Settings.About.privacy),
                systemImage: "shield",
                url: "https://www.opsek.io/"
            )
            aboutDivider
            AboutLinkButton(
                title: String(localized: L.Settings.About.github),
                systemImage: nil,
                url: "https://github.com/Opsek/opsek-hardening"
            )
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(cardShape)
        .help(String(localized: L.Settings.About.help))
    }

    /// Vertical hairline between the About links (handoff: 1×20, `line10`).
    private var aboutDivider: some View {
        Rectangle()
            .fill(OpsekColors.line10)
            .frame(width: 1, height: 20)
    }

    // MARK: - We protect

    /// Ink brand card, dark in both themes (handoff `--inkcard`).
    private var weProtectBanner: some View {
        HStack(spacing: 13) {
            OpsekMark(size: 24)
            VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                Text(String(localized: L.Settings.WeProtect.title))
                    .opsekFont(.labelMedium)
                    .foregroundStyle(OpsekColors.textOnChrome)
                Text(String(localized: L.Settings.WeProtect.body))
                    .opsekFont(Self.weProtectBodyFont)
                    .lineSpacing(4)
                    .foregroundStyle(OpsekColors.textOnChromeSecondary)
            }
            Spacer()
            PrimaryButton(String(localized: L.Settings.WeProtect.cta), size: .sm) {
                NSWorkspace.shared.open(URL(string: "https://www.opsek.io/")!)
            }
        }
        .padding(.horizontal, 17)
        .padding(.vertical, OpsekSpacing.lg)
        .background(
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.card, style: .continuous)
                .fill(OpsekColors.inkCard)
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
            RoundedRectangle(cornerRadius: OpsekSpacing.Radius.banner, style: .continuous)
                .fill(OpsekColors.danger.opacity(0.12))
        )
        .accessibilityHint(Text(L.Settings.PersistError.a11yHint))
    }
}

/// Ghost link of the About card: flex-1, 38pt tall, radius-8 `fill05` wash
/// and ink label on hover (handoff ghost buttons).
private struct AboutLinkButton: View {
    let title: String
    /// SF Symbol name; nil renders the GitHub mark instead.
    let systemImage: String?
    let url: String

    @State private var isHovering = false
    @Environment(\.opsekUIScale) private var uiScale

    var body: some View {
        Button {
            if let destination = URL(string: url) {
                NSWorkspace.shared.open(destination)
            }
        } label: {
            HStack(spacing: 9) {
                Group {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .opsekFont(.iconMedium)
                    } else {
                        GitHubMark(size: 15 * uiScale)
                    }
                }
                .accessibilityHidden(true)
                Text(title)
                    .opsekFont(.labelSmall)
            }
            .foregroundStyle(isHovering ? OpsekColors.textPrimary : OpsekColors.textSecondary)
            .frame(maxWidth: .infinity)
            .frame(height: 38)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.row, style: .continuous)
                    .fill(isHovering ? OpsekColors.fill05 : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .accessibilityLabel(Text(L.Settings.About.openLink(title)))
    }
}

/// Inert updater for previews/tests when no real service is injected.
private struct UnavailableUpdater: UpdateChecking {
    func fetchLatest() async throws -> AppRelease {
        throw UpdateCheckError.noPublishedRelease
    }

    func downloadVerified(_ release: AppRelease) async throws -> URL {
        throw UpdateDownloadError.verificationNotConfigured
    }
}
