import Foundation
import Domain

/// Drives the Updates card on the Settings page: app version identity and
/// the on-demand GitHub release check.
@MainActor
public final class AboutSettingsViewModel: ObservableObject {
    public let installedVersion: String
    public let buildNumber: String

    @Published public private(set) var isChecking: Bool = false
    @Published public private(set) var lastResult: UpdateCheckResult?
    @Published public private(set) var lastError: String?

    private let checkForUpdates: CheckForUpdatesUseCase

    public init(
        checkForUpdates: CheckForUpdatesUseCase,
        installedVersion: String,
        buildNumber: String
    ) {
        self.checkForUpdates = checkForUpdates
        self.installedVersion = installedVersion
        self.buildNumber = buildNumber
    }

    public func checkForUpdates() async {
        isChecking = true
        lastError = nil
        defer { isChecking = false }
        do {
            lastResult = try await checkForUpdates()
        } catch {
            lastError = error.localizedDescription
        }
    }
}
