import AppKit
import Combine
import Domain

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

        Publishers.CombineLatest(appState.$latestScore, appState.$latestAuditAt)
            .sink { [weak self] _, _ in
                self?.refresh()
            }
            .store(in: &cancellables)
    }

    // MARK: - Install / remove

    private func install() {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "shield.lefthalf.filled", accessibilityDescription: "macOS hardening")
        item.button?.imagePosition = .imageOnly
        statusItem = item
        refresh()
        rebuildMenu()
    }

    private func remove() {
        guard let item = statusItem else { return }
        NSStatusBar.system.removeStatusItem(item)
        statusItem = nil
    }

    // MARK: - Refresh

    private func refresh() {
        guard let item = statusItem else { return }
        let band = SecurityScoreBand(score: appState?.latestScore)
        item.button?.contentTintColor = tint(for: band)
        rebuildMenu()
    }

    private func rebuildMenu() {
        guard let item = statusItem else { return }
        let menu = NSMenu()

        let scoreItem = NSMenuItem(title: scoreLine, action: nil, keyEquivalent: "")
        scoreItem.isEnabled = false
        menu.addItem(scoreItem)

        if let auditDate = appState?.latestAuditAt {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .short
            let lastAuditItem = NSMenuItem(
                title: "Last audit: \(formatter.string(from: auditDate))",
                action: nil,
                keyEquivalent: ""
            )
            lastAuditItem.isEnabled = false
            menu.addItem(lastAuditItem)
        }

        menu.addItem(.separator())

        let rerunItem = NSMenuItem(
            title: "Re-run audit",
            action: #selector(rerunAudit),
            keyEquivalent: "r"
        )
        rerunItem.target = self
        menu.addItem(rerunItem)

        let openItem = NSMenuItem(
            title: "Open the app",
            action: #selector(openMainWindow),
            keyEquivalent: "o"
        )
        openItem.target = self
        menu.addItem(openItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        menu.addItem(quitItem)

        item.menu = menu
    }

    private var scoreLine: String {
        if let score = appState?.latestScore {
            return "Security score: \(score) / 100"
        }
        return "Security score: not yet measured"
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
        auditTask = Task { [weak appState] in
            guard let appState else { return }
            do {
                let output = try await appState.container.runSecurityAudit()
                appState.recordAudit(score: output.score)
            } catch {
                // Non-fatal: keep current state and surface nothing to avoid
                // a noisy notification stream. The dashboard surfaces errors.
            }
        }
    }

    @objc private func openMainWindow() {
        NSApp.activate(ignoringOtherApps: true)
        // Bring the main window forward. SwiftUI registers a default window
        // we can target by activating the app and letting AppKit pick it.
        if let window = NSApp.windows.first(where: { $0.isVisible || $0.canBecomeMain }) {
            window.makeKeyAndOrderFront(nil)
        }
    }
}
