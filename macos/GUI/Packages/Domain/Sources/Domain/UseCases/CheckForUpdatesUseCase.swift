import Foundation

/// Compares the installed version against the latest release fetched from
/// the upstream feed.
///
/// The version comparison is a lenient semver: each component is parsed as
/// an Int and compared lexicographically. Suffixes (-beta, +build) are
/// stripped before comparison. The comparison is enough for the update
/// banner in the About tab, but it is not a full semver implementation.
public struct CheckForUpdatesUseCase: Sendable {
    private let updater: UpdateChecking
    private let installedVersionProvider: @Sendable () -> String

    public init(
        updater: UpdateChecking,
        installedVersionProvider: @escaping @Sendable () -> String
    ) {
        self.updater = updater
        self.installedVersionProvider = installedVersionProvider
    }

    public func callAsFunction() async throws -> UpdateCheckResult {
        let latest = try await updater.fetchLatest()
        let installed = installedVersionProvider()
        let available = Self.isVersion(latest.version, newerThan: installed)
        return UpdateCheckResult(
            installedVersion: installed,
            latest: latest,
            isUpdateAvailable: available
        )
    }

    /// `true` when `candidate` represents a strictly newer version than
    /// `current`. Both strings are normalised through `parse(_:)` and
    /// compared component by component, padded with zeros on the right
    /// when lengths differ.
    static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let lhs = parse(candidate)
        let rhs = parse(current)
        let count = max(lhs.count, rhs.count)
        for i in 0..<count {
            let l = i < lhs.count ? lhs[i] : 0
            let r = i < rhs.count ? rhs[i] : 0
            if l != r { return l > r }
        }
        return false
    }

    /// Splits a version into integer components. A leading "v" is dropped,
    /// and so is everything from the first character that is not a digit or
    /// a dot, such as "-beta". Examples:
    ///   "1.2.3"        -> [1, 2, 3]
    ///   "v0.10.0"      -> [0, 10, 0]
    ///   "2.0.0-beta.1" -> [2, 0, 0]
    ///   "0.1"          -> [0, 1]
    ///   ""             -> [0]
    static func parse(_ raw: String) -> [Int] {
        let trimmed = raw.lowercased().hasPrefix("v") ? String(raw.dropFirst()) : raw
        let core = trimmed.prefix { $0.isNumber || $0 == "." }
        let parts = core.split(separator: ".", omittingEmptySubsequences: true)
        let mapped = parts.compactMap { Int($0) }
        return mapped.isEmpty ? [0] : mapped
    }
}
