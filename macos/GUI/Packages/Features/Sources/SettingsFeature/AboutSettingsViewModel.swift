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

    /// URL of the GitHub commit page when the build number looks like a
    /// git short hash: 7 to 12 lowercase hex characters with at least one
    /// letter a-f. Nil for plain numeric or non-hash build numbers.
    public var buildCommitURL: URL? {
        let hexDigits = Set("0123456789abcdef")
        let hexLetters = Set("abcdef")
        guard (7...12).contains(buildNumber.count),
              buildNumber.allSatisfy({ hexDigits.contains($0) }),
              buildNumber.contains(where: { hexLetters.contains($0) })
        else { return nil }
        // Same repo the update checker queries (GitHubReleaseUpdateService
        // defaults to Opsek/OSs-security); the two must not disagree.
        return URL(string: "https://github.com/Opsek/OSs-security/commit/\(buildNumber)")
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
