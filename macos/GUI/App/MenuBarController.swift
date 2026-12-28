import AppKit
import Combine
import Domain
import DashboardFeature
import Localization

/// Owns the `NSStatusItem` shown in the system menu bar. The shield icon is
/// tinted based on the latest security score (green ≥80 / orange 50-79 /
/// red <50 / muted when unknown). Toggleable via `AppSettings.showInMenuBar`.
@MainActor
final class MenuBarController {
    private weak var appState: AppState?
    private var statusItem: NSStatusItem?
    private var cancellables = Set<AnyCancellable>()
    private var auditTask: Task<Void, Never>?

    init(appState: AppState) {
        self.appState = appState
        observeAppState()
        if appState.settings.showInMenuBar {
            install()
        }
    }

    // MARK: - Observation

    private func observeAppState() {
        guard let appState else { return }

        appState.$settings
            .map(\.showInMenuBar)
            .removeDuplicates()
            .sink { [weak self] enabled in
                if enabled {
                    self?.install()
                } else {
                    self?.remove()
                }
            }
            .store(in: &cancellables)

        appState.dashboardViewModel.currentAudit
            .sink { [weak self] output in
                self?.refresh(output)
            }
            .store(in: &cancellables)
    }

    // MARK: - Install / remove

    private func install() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(
            systemSymbolName: "shield.lefthalf.filled",
            accessibilityDescription: String(localized: L.MenuBar.accessibilityDescription)
        )
        item.button?.imagePosition = .imageOnly
        statusItem = item
        let dashboard = appState?.dashboardViewModel
        refresh(dashboard?.isStale == false ? dashboard?.auditOutput : nil)
    }

    private func remove() {
        guard let item = statusItem else { return }
        NSStatusBar.system.removeStatusItem(item)
        statusItem = nil
    }

    // MARK: - Refresh

    private func refresh(_ audit: RunSecurityAuditUseCase.Output?) {
        guard let item = statusItem else { return }
        let band = SecurityScoreBand(score: audit?.score)
        item.button?.contentTintColor = tint(for: band)

        let menu = NSMenu()

        let scoreItem = NSMenuItem(title: scoreLine(audit?.score), action: nil, keyEquivalent: "")
        scoreItem.isEnabled = false
        menu.addItem(scoreItem)

        if let auditDate = audit?.summary.timestamp {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            let lastAuditItem = NSMenuItem(
                title: String(localized: L.MenuBar.lastAudit(formatter.string(from: auditDate))),
                action: nil,
                keyEquivalent: ""
            )
            lastAuditItem.isEnabled = false
            menu.addItem(lastAuditItem)
        }

        menu.addItem(.separator())

        let rerunItem = NSMenuItem(
            title: String(localized: L.MenuBar.rerunAudit),
            action: #selector(rerunAudit),
            keyEquivalent: "r"
        )
        rerunItem.target = self
        menu.addItem(rerunItem)

        let openItem = NSMenuItem(
            title: String(localized: L.MenuBar.openApp),
            action: #selector(openMainWindow),
            keyEquivalent: "o"
        )
        openItem.target = self
        menu.addItem(openItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: String(localized: L.MenuBar.quit),
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        menu.addItem(quitItem)

        item.menu = menu
    }

    private func scoreLine(_ score: Int?) -> String {
        if let score {
            return String(localized: L.MenuBar.score(score))
        }
        return String(localized: L.MenuBar.scoreUnknown)
    }

    private func tint(for band: SecurityScoreBand) -> NSColor {
        switch band {
        case .strong: return NSColor.systemGreen
        case .fair:   return NSColor.systemOrange
        case .weak:   return NSColor.systemRed
        case .unknown: return NSColor.secondaryLabelColor
        }
    }

    // MARK: - Actions

    @objc private func rerunAudit() {
        guard let appState else { return }
        auditTask?.cancel()
        // Run through the dashboard's ViewModel so a re-run from the menu and a
        // re-run from the dashboard share one audit path: the dashboard UI and
        // the menu bar score (which observes the same ViewModel) both update.
        auditTask = Task { [weak appState] in
            await appState?.dashboardViewModel.refreshAudit()
        }
    }

    @objc private func openMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        // Bring the main window forward. SwiftUI registers a default window
        // that the app can target by activating itself and letting AppKit
        // pick it.
        if let window = NSApp.windows.first(where: { $0.isVisible || $0.canBecomeMain }) {
            window.makeKeyAndOrderFront(nil)
        }
    }
}
