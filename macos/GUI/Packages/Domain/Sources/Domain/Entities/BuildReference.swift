import Foundation

/// A marketing version alone is not proof of a release. Local Xcode builds
/// can have the same version as an installer containing different code.
public struct BuildReference: Sendable {
    private static let repository = URL(string: "https://github.com/Opsek/osk-device-hardening")!

    public let version: String
    public let pageURL: URL
    public let commitURL: URL?
    public let destination: Destination

    public enum Destination: Equatable, Sendable {
        case release
        case commit(String)
        case releases
    }

    public init(version: String, build: String, releaseTag: String? = nil, sourceCommit: String? = nil) {
        self.version = version
        // A stamped full SHA also covers short hashes made only of digits. Without
        // one, a plain number is a build counter and never a commit.
        let hash: String? = if let sourceCommit, build.count >= 7, sourceCommit.hasPrefix(build),
                               Self.matches(sourceCommit, "[0-9a-f]{40}") {
            sourceCommit
        } else {
            Self.matches(build, "(?=.*[a-f])([0-9a-f]{7,12}|[0-9a-f]{40})") ? build : nil
        }
        commitURL = hash.map { Self.repository.appendingPathComponent("commit/\($0)") }

        let releases = Self.repository.appendingPathComponent("releases")
        if let releaseTag, releaseTag == "v" + version, Self.matches(version, "[0-9]+\\.[0-9]+\\.[0-9]+") {
            destination = .release
            pageURL = releases.appendingPathComponent("tag/\(releaseTag)")
        } else if let commitURL {
            destination = .commit(build)
            pageURL = commitURL
        } else {
            destination = .releases
            pageURL = releases
        }
    }

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: "\\A(?:\(pattern))\\z", options: .regularExpression) != nil
    }
}
