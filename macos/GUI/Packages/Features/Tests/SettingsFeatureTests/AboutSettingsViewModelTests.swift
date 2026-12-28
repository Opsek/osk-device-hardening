import XCTest
import Domain
@testable import SettingsFeature

private final class StubUpdater: UpdateChecking, @unchecked Sendable {
    var onDownload: (@MainActor @Sendable () -> Void)?
    var fetchError: Error?
    var downloadResult: Result<URL, Error> = .failure(UpdateDownloadError.verificationNotConfigured)

    func fetchLatest() async throws -> AppRelease {
        if let fetchError { throw fetchError }
        return AppRelease(version: "9.9.9", pageURL: URL(string: "https://github.com/Opsek/osk-device-hardening/releases")!)
    }

    func downloadVerified(_ release: AppRelease) async throws -> URL {
        await onDownload?()
        return try downloadResult.get()
    }
}

@MainActor
final class AboutSettingsViewModelTests: XCTestCase {
    private let release = AppRelease(
        version: "9.9.9",
        pageURL: URL(string: "https://github.com/Opsek/osk-device-hardening/releases")!
    )

    private func makeViewModel(_ updater: StubUpdater, wired: Bool = true) -> AboutSettingsViewModel {
        AboutSettingsViewModel(
            checkForUpdates: CheckForUpdatesUseCase(updater: updater) { "1.0.0" },
            downloadUpdate: wired ? DownloadVerifiedUpdateUseCase(updater: updater) : nil,
            installedVersion: "1.0.0",
            buildNumber: "1"
        )
    }

    func testCheckButtonIsUnavailableUntilTheDownloadEnds() async {
        let updater = StubUpdater()
        let model = makeViewModel(updater)
        var observedDownload = false
        updater.onDownload = { [weak model] in
            observedDownload = true
            XCTAssertEqual(model?.canCheckForUpdates, false)
        }
        _ = await model.downloadVerified(release)
        XCTAssertTrue(observedDownload)
        XCTAssertTrue(model.canCheckForUpdates)
    }

    func testUpdateFailureUsesLocalizedCopyInsteadOfRawServerText() async {
        let updater = StubUpdater()
        updater.fetchError = UpdateCheckError.decoding(message: "malformed release json")
        let model = makeViewModel(updater)
        await model.checkForUpdates()
        XCTAssertFalse(model.lastError?.isEmpty ?? true)
        XCTAssertFalse(model.lastError?.contains("malformed release json") ?? true)
    }

    func testFailedRecheckClearsObsoleteRelease() async {
        let updater = StubUpdater()
        let model = makeViewModel(updater)
        await model.checkForUpdates()
        XCTAssertNotNil(model.lastResult)
        updater.fetchError = URLError(.notConnectedToInternet)
        await model.checkForUpdates()
        XCTAssertNotNil(model.lastError)
        XCTAssertNil(model.lastResult)
    }

    func testVerifiedFileIsReturnedAndKept() async {
        let updater = StubUpdater()
        let file = URL(fileURLWithPath: "/tmp/OpsekHardening-9.9.9.dmg")
        updater.downloadResult = .success(file)
        let viewModel = makeViewModel(updater)

        let local = await viewModel.downloadVerified(release)

        XCTAssertEqual(local, file)
        XCTAssertEqual(viewModel.verifiedFile, file)
        XCTAssertNil(viewModel.downloadFailure)
        XCTAssertFalse(viewModel.isDownloading)
    }

    func testFailedVerificationReturnsNothingToOpen() async {
        let updater = StubUpdater()
        updater.downloadResult = .failure(UpdateDownloadError.badSignature)
        let viewModel = makeViewModel(updater)

        let local = await viewModel.downloadVerified(release)

        XCTAssertNil(local)
        XCTAssertNil(viewModel.verifiedFile)
        XCTAssertEqual(viewModel.downloadFailure, .badSignature)
    }

    func testUnwiredDownloaderFailsClosed() async {
        let viewModel = makeViewModel(StubUpdater(), wired: false)

        let local = await viewModel.downloadVerified(release)

        XCTAssertNil(local)
        XCTAssertEqual(viewModel.downloadFailure, .verificationNotConfigured)
    }

    func testNewCheckClearsThePreviousDownloadOutcome() async {
        let updater = StubUpdater()
        updater.downloadResult = .failure(UpdateDownloadError.unsignedRelease)
        let viewModel = makeViewModel(updater)
        _ = await viewModel.downloadVerified(release)

        await viewModel.checkForUpdates()

        XCTAssertNil(viewModel.downloadFailure)
        XCTAssertNil(viewModel.verifiedFile)
    }
}
