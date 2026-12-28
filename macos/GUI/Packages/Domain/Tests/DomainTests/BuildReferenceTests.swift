import XCTest
import Domain

final class BuildReferenceTests: XCTestCase {
    private let repo = "https://github.com/Opsek/osk-device-hardening"

    func testPackageLinksToItsOwnReleaseEvenWhenItHasABuildHash() {
        let ref = BuildReference(version: "2.3.4", build: "3abc123", releaseTag: "v2.3.4")
        XCTAssertEqual(ref.destination, .release)
        XCTAssertEqual(ref.pageURL.absoluteString, repo + "/releases/tag/v2.3.4")
        XCTAssertEqual(ref.commitURL?.absoluteString, repo + "/commit/3abc123")
    }

    func testBuildsWithoutAMatchingReleaseUseTheirSourceCommit() {
        for tag in [nil, "", "v2.3.5", "v2.3.4?query", "../latest"] {
            let ref = BuildReference(version: "2.3.4", build: "c5f1d7d", releaseTag: tag)
            XCTAssertEqual(ref.destination, .commit("c5f1d7d"))
            XCTAssertEqual(ref.pageURL.absoluteString, repo + "/commit/c5f1d7d")
        }
    }

    func testStampedSHAResolvesNumericBuildAndMustMatchPrefix() {
        let hash = "1234567" + String(repeating: "a", count: 33)
        let ref = BuildReference(version: "1.2.3", build: "1234567", sourceCommit: hash)
        XCTAssertEqual(ref.destination, .commit("1234567"))
        XCTAssertEqual(ref.pageURL.absoluteString, repo + "/commit/" + hash)
        let mismatch = BuildReference(version: "1.2.3", build: "7654321", sourceCommit: hash)
        XCTAssertEqual(mismatch.destination, .releases)
    }

    func testPlainBuildsNeverGuessAReleaseOrAcceptArbitraryLinks() {
        for build in ["1", "1234567", "", "abc", "aa/../b", "deadbeef?ref", "https://example.com"] {
            let ref = BuildReference(version: "1.0.0", build: build)
            XCTAssertEqual(ref.destination, .releases)
            XCTAssertEqual(ref.pageURL.absoluteString, repo + "/releases")
        }
        for version in ["1..0", "1.0.0/../", "1.0.0?x", "1.0.0#bad"] {
            let ref = BuildReference(version: version, build: "1", releaseTag: "v" + version)
            XCTAssertEqual(ref.pageURL.absoluteString, repo + "/releases")
        }
    }
}
