import XCTest
@testable import Domain

private final class StubUpdater: UpdateChecking, @unchecked Sendable {
    var stubbedRelease: AppRelease = AppRelease(
        version: "1.0.0",
        pageURL: URL(string: "https://example.com")!
    )
    var stubbedError: Error?
    func fetchLatest() async throws -> AppRelease {
        if let stubbedError { throw stubbedError }
        return stubbedRelease
    }
}

final class CheckForUpdatesUseCaseTests: XCTestCase {
    func testReportsUpdateAvailableWhenLatestIsNewer() async throws {
        let updater = StubUpdater()
        updater.stubbedRelease = AppRelease(version: "0.2.0", pageURL: URL(string: "https://example.com")!)
        let useCase = CheckForUpdatesUseCase(updater: updater) { "0.1.0" }

        let result = try await useCase()

        XCTAssertEqual(result.installedVersion, "0.1.0")
        XCTAssertEqual(result.latest.version, "0.2.0")
        XCTAssertTrue(result.isUpdateAvailable)
    }

    func testNoUpdateWhenInstalledEqualsLatest() async throws {
        let updater = StubUpdater()
        updater.stubbedRelease = AppRelease(version: "0.1.0", pageURL: URL(string: "https://example.com")!)
        let useCase = CheckForUpdatesUseCase(updater: updater) { "0.1.0" }

        let result = try await useCase()
        XCTAssertFalse(result.isUpdateAvailable)
    }

    func testNoUpdateWhenInstalledIsNewer() async throws {
        let updater = StubUpdater()
        updater.stubbedRelease = AppRelease(version: "0.1.0", pageURL: URL(string: "https://example.com")!)
        let useCase = CheckForUpdatesUseCase(updater: updater) { "0.2.0" }

        let result = try await useCase()
        XCTAssertFalse(result.isUpdateAvailable)
    }

    func testPropagatesNetworkError() async {
        let updater = StubUpdater()
        updater.stubbedError = UpdateCheckError.network(message: "offline")
        let useCase = CheckForUpdatesUseCase(updater: updater) { "0.1.0" }

        do {
            _ = try await useCase()
            XCTFail("Expected network error")
        } catch UpdateCheckError.network {
            // expected
        } catch {
            XCTFail("Unexpected: \(error)")
        }
    }

    // MARK: - Version parser

    func testParseHandlesLeadingVAndSuffix() {
        XCTAssertEqual(CheckForUpdatesUseCase.parse("v1.2.3"), [1, 2, 3])
        XCTAssertEqual(CheckForUpdatesUseCase.parse("2.0.0-beta.1"), [2, 0, 0])
        XCTAssertEqual(CheckForUpdatesUseCase.parse("0.10.0"), [0, 10, 0])
        XCTAssertEqual(CheckForUpdatesUseCase.parse("0.1"), [0, 1])
        XCTAssertEqual(CheckForUpdatesUseCase.parse(""), [0])
    }

    func testComparisonAcrossLengths() {
        XCTAssertTrue(CheckForUpdatesUseCase.isVersion("1.0.0", newerThan: "0.9.9"))
        XCTAssertTrue(CheckForUpdatesUseCase.isVersion("1.10.0", newerThan: "1.9.0"))
        XCTAssertFalse(CheckForUpdatesUseCase.isVersion("1.0", newerThan: "1.0.0"))
        XCTAssertFalse(CheckForUpdatesUseCase.isVersion("0.9", newerThan: "1.0"))
        XCTAssertTrue(CheckForUpdatesUseCase.isVersion("1.0.1", newerThan: "1.0"))
    }
}
