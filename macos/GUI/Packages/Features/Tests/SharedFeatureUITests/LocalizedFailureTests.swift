import Domain
import Localization
import SharedFeatureUI
import XCTest

final class LocalizedFailureTests: XCTestCase {
    func testTechnicalDetailsStayOutOfTranslatedMessages() {
        let diagnostic = "The generator printed no profile."
        XCTAssertEqual(LocalizedFailure.message(for: MDMGenerationError.generationFailed(message: diagnostic)),
                       String(localized: L.Failure.profile))
        XCTAssertEqual(LocalizedFailure.message(for: BackupError.restoreFailed(message: "rollback exited 1")),
                       String(localized: L.Failure.restore))
        XCTAssertEqual(LocalizedFailure.message(for: BackupError.purgeFailed(message: "rm exited 1")),
                       String(localized: L.Failure.purge))
        let failure = SecurityAuditError.scriptFailed(exitCode: 23, stderr: "The security check returned no results.")
        XCTAssertEqual(LocalizedFailure.message(for: failure),
                       String(format: String(localized: L.Failure.audit), Int64(23)))
    }

    func testProtectedFolderAndPartialApplyKeepActionableGuidance() {
        let blocked = SecurityAuditError.scriptFailed(exitCode: 1, stderr: "Operation not permitted")
        XCTAssertTrue(LocalizedFailure.message(for: blocked).contains("/Applications"))
        let exit = String(format: String(localized: L.Failure.exit), Int64(42))
        XCTAssertEqual(LocalizedFailure.message(for: HardeningError.applyFailed(exitCode: 42)), exit)
        XCTAssertEqual(LocalizedFailure.message(for: ShellExecutionError.nonZeroExit(status: 42)), exit)
        let path = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        XCTAssertTrue(LocalizedFailure.message(for: BackupError.backupRootInaccessible(path)).contains(path.path))
        XCTAssertEqual(LocalizedFailure.message(for: UpdateCheckError.network(message: "raw network details")),
                       String(localized: L.Failure.updateNetwork))
    }
}
