import SwiftUI
import AppKit
import Domain
import DesignSystem
import Localization

public struct SettingsView: View {
    @StateObject private var viewModel: SettingsViewModel
    @StateObject private var aboutViewModel: AboutSettingsViewModel

    private let hasAbout: Bool
    @Environment(\.opsekUIScale) private var uiScale

    private static let weProtectBodyFont = OpsekFontStyle(size: 12, weight: .regular, relativeTo: .body)

    public init(viewModel: SettingsViewModel, aboutViewModel: AboutSettingsViewModel? = nil) {
        _viewModel = StateObject(wrappedValue: viewModel)
        // A StateObject needs a concrete instance. When the caller wires no
        // update checker, as in previews and tests, use an inert view model.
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
        GeometryReader { page in
            let detailed = page.size.width - 2 * OpsekSpacing.xl >= 960 * uiScale
            OpsekPageScrollView {
                VStack(alignment: .leading, spacing: 22 * uiScale) {
                    if let error = viewModel.lastPersistError {
                        persistErrorBanner(message: error)
                    }
                    section(title: String(localized: L.Settings.Tabs.general)) {
                        generalCard(detailed: detailed)
                    }
                    if hasAbout {
                        section(title: String(localized: L.Settings.Tabs.updates)) { updatesCard }
                    }
                    section(title: String(localized: L.Settings.Tabs.about)) {
                        aboutCard(detailed: detailed)
                    }
                    weProtectBanner
                }
                .padding(.top, OpsekSpacing.lg * uiScale)
            }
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
        VStack(alignment: .leading, spacing: 9 * uiScale) {
            Text(title)
                .opsekFont(.labelMedium)
                .foregroundStyle(OpsekColors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private var rowDivider: some View {
        Rectangle().fill(OpsekColors.divider).frame(height: 1)
    }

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
        .padding(.vertical, 14 * uiScale)
    }

    // MARK: - General

    private func generalCard(detailed: Bool) -> some View {
        let language = String(localized: L.Settings.General.language)
        let appearance = String(localized: L.Settings.General.theme)
        return VStack(spacing: 0) {
            settingRow(language, subtitle: String(localized: L.Settings.General.languageHint)) {
                SettingsPicker(label: language, selection: viewModel.language,
                               options: LanguageCode.allCases.filter(\.isAvailable).map { ($0, $0.displayName) })
                    .frame(width: 180 * uiScale)
            }
            rowDivider
            settingRow(appearance, subtitle: detailed ? String(localized: L.Settings.General.themeHint) : nil) {
                SettingsPicker(label: appearance, selection: viewModel.theme, options: [
                    (.system, String(localized: L.Settings.General.ThemeOption.system)),
                    (.light, String(localized: L.Settings.General.ThemeOption.light)),
                    (.dark, String(localized: L.Settings.General.ThemeOption.dark))
                ])
                .frame(width: 180 * uiScale)
            }
            rowDivider
            settingRow(String(localized: L.Settings.General.showInMenuBar),
                       subtitle: detailed ? String(localized: L.Settings.General.menuHint) : nil) {
                Toggle(isOn: viewModel.showInMenuBar) {
                    Text(L.Settings.General.showInMenuBar)
                }
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(OpsekColors.accent)
            }
        }
        .opsekPanel()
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
                OpsekButton(
                    .secondary, aboutViewModel.isChecking
                        ? String(localized: L.Settings.Updates.checking)
                        : String(localized: L.Settings.Updates.check),
                    size: .sm
                ) {
                    Task { await aboutViewModel.checkForUpdates() }
                }
                .disabled(!aboutViewModel.canCheckForUpdates)
            }
            .padding(.horizontal, 17)
            .padding(.vertical, 14 * uiScale)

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
        .opsekPanel()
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
                        .underline()
                        .foregroundStyle(OpsekColors.warning)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L.Settings.Updates.openCommit(aboutViewModel.buildNumber)))
                Text(String(localized: L.Settings.Updates.versionCloseParen))
                    .foregroundStyle(OpsekColors.textMuted)
            }
            .opsekFont(.caption)
        } else {
            Text(L.Settings.Updates.version(
                version: aboutViewModel.installedVersion,
                build: aboutViewModel.buildNumber
            ))
                .opsekFont(.caption)
                .foregroundStyle(OpsekColors.textMuted)
        }
    }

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
                OpsekButton(
                    .primary, aboutViewModel.isDownloading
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

    private func aboutCard(detailed: Bool) -> some View {
        HStack(spacing: 0) {
            AboutLinkButton(
                title: String(localized: L.Settings.About.audits),
                detail: detailed ? L.Settings.About.auditsHint : nil,
                systemImage: "globe",
                url: "https://github.com/Opsek/osk-device-hardening/tree/main/audits"
            )
            aboutDivider
            AboutLinkButton(
                title: String(localized: L.Settings.About.privacy),
                detail: detailed ? L.Settings.About.privacyHint : nil,
                systemImage: "shield",
                url: "https://github.com/Opsek/osk-device-hardening/blob/main/README.md#updates-and-privacy"
            )
            aboutDivider
            AboutLinkButton(
                title: String(localized: L.Settings.About.github),
                detail: detailed ? L.Settings.About.githubHint : nil,
                systemImage: nil,
                url: "https://github.com/Opsek/osk-device-hardening"
            )
        }
        .padding(.horizontal, detailed ? 0 : 10)
        .padding(.vertical, detailed ? 0 : 7)
        .opsekPanel()
        .help(String(localized: L.Settings.About.help))
    }

    private var aboutDivider: some View {
        Rectangle()
            .fill(OpsekColors.divider)
            .frame(width: 1, height: 20 * uiScale)
    }

    // MARK: - We protect

    /// Ink brand card, dark in both themes (handoff `--inkcard`).
    private var weProtectBanner: some View {
        HStack(spacing: 13) {
            OpsekMark(size: 24 * uiScale)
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
            Link(destination: URL(string: "https://www.opsek.io/")!) {
                HStack(spacing: OpsekSpacing.sm * uiScale) {
                    Text(L.Settings.WeProtect.cta)
                    Image(systemName: "arrow.up.right")
                        .opsekFont(.iconSmall)
                        .foregroundStyle(OpsekColors.accentMuted)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(OpsekButtonStyle(.external, size: .sm))
            .fixedSize()
            .help(Text(L.Root.visitOpsek))
        }
        .padding(.horizontal, 17)
        .padding(.vertical, OpsekSpacing.lg * uiScale)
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

/// Keep the entire field as a native pop-up target. AppKit's bezel stops
/// growing at large control size, so the visible label follows the window zoom.
private struct SettingsPicker<Value: Equatable>: View {
    let label: String
    @Binding var selection: Value
    let options: [(Value, String)]
    @Environment(\.opsekUIScale) private var scale
    @State private var hovering = false
    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: OpsekButtonSize.sm.radius * scale, style: .continuous)
        NativeSettingsMenu(label: label, selection: $selection, options: options)
            .focused($focused)
            .frame(height: OpsekButtonSize.sm.height * scale)
            .background(hovering ? OpsekColors.fill09 : OpsekColors.fill05, in: shape)
            .overlay {
                HStack(spacing: OpsekSpacing.sm * scale) {
                    Text(verbatim: options.first { $0.0 == selection }?.1 ?? "")
                        .opsekFont(.bodyEmphasis)
                        .lineLimit(1)
                        .minimumScaleFactor(0.9)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                        .opsekFont(.iconCaption)
                }
                .foregroundStyle(OpsekColors.textPrimary)
                .padding(.horizontal, OpsekSpacing.md * scale)
                .frame(maxHeight: .infinity)
                .overlay(shape.strokeBorder(
                    focused ? OpsekColors.warning : (hovering ? OpsekColors.line28 : OpsekColors.border),
                    lineWidth: focused ? 2 : 1
                ))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .onHover { hovering = $0 }
    }
}

private struct NativeSettingsMenu<Value: Equatable>: NSViewRepresentable {
    let label: String
    @Binding var selection: Value
    let options: [(Value, String)]

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSPopUpButton {
        let menu = NSPopUpButton(frame: .zero, pullsDown: false)
        menu.isTransparent = true
        menu.target = context.coordinator
        menu.action = #selector(Coordinator.choose(_:))
        menu.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return menu
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSPopUpButton, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: nsView.intrinsicContentSize)
    }

    func updateNSView(_ menu: NSPopUpButton, context: Context) {
        menu.isEnabled = context.environment.isEnabled
        let scale = context.environment.opsekUIScale
        menu.controlSize = scale > 1.2 ? .large : .regular
        menu.font = .systemFont(ofSize: 13 * scale)
        menu.setAccessibilityLabel(label)
        let titles = options.map(\.1)
        if menu.itemTitles != titles {
            menu.removeAllItems()
            menu.addItems(withTitles: titles)
        }
        let selected = options.firstIndex { $0.0 == selection } ?? -1
        if menu.indexOfSelectedItem != selected { menu.selectItem(at: selected) }
        context.coordinator.onSelect = { index in
            guard options.indices.contains(index) else { return }
            selection = options[index].0
        }
    }

    @MainActor
    final class Coordinator: NSObject {
        var onSelect: ((Int) -> Void)?
        @objc func choose(_ sender: NSPopUpButton) { onSelect?(sender.indexOfSelectedItem) }
    }
}

/// Link button of the About card, styled like the handoff ghost buttons.
private struct AboutLinkButton: View {
    let title: String
    let detail: LocalizedStringResource?
    /// SF Symbol name. Nil renders the GitHub mark instead.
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
            HStack(spacing: 9 * uiScale) {
                Group {
                    if let systemImage {
                        Image(systemName: systemImage)
                            .opsekFont(.iconMedium)
                    } else {
                        GitHubMark(size: 15 * uiScale)
                    }
                }
                .accessibilityHidden(true)
                if let detail {
                    VStack(alignment: .leading, spacing: OpsekSpacing.xxs) {
                        Text(title)
                            .opsekFont(.labelMedium)
                            .foregroundStyle(OpsekColors.textPrimary)
                        Text(detail)
                            .opsekFont(.caption)
                            .foregroundStyle(OpsekColors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right")
                        .opsekFont(.iconSmall)
                        .accessibilityHidden(true)
                } else {
                    Text(title).opsekFont(.labelSmall)
                }
            }
            .foregroundStyle(isHovering ? OpsekColors.textPrimary : OpsekColors.textSecondary)
            .padding(.horizontal, detail == nil ? 0 : 17)
            .padding(.vertical, detail == nil ? 0 : 14 * uiScale)
            .frame(maxWidth: .infinity, minHeight: 38 * uiScale)
            .background(
                RoundedRectangle(cornerRadius: OpsekSpacing.Radius.row, style: .continuous)
                    .fill(isHovering ? OpsekColors.fill05 : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovering)
        .accessibilityLabel(Text(L.Settings.About.openLink(title)))
        .accessibilityHint(Text(detail.map { String(localized: $0) } ?? ""))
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
