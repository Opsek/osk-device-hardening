import XCTest
import Domain
@testable import Data

final class DefaultPermissionServiceTests: XCTestCase {
    func testAdminUserStatusIsConsistentWithIdGroups() async {
        let service = DefaultPermissionService()
        let status = await service.status(of: .adminUser)
        let isAdminAccordingToShell = systemAdminProbe()

        switch status {
        case .granted:
            XCTAssertTrue(
                isAdminAccordingToShell,
                "Service reported admin but `id -Gn` does not include 'admin'."
            )
        case .denied(let remediation):
            XCTAssertFalse(
                isAdminAccordingToShell,
                "Service reported non-admin but `id -Gn` includes 'admin'."
            )
            XCTAssertEqual(remediation.title, DefaultPermissionService.adminUserRemediation.title)
        }
    }

    func testFullDiskAccessProbeUsesInjectedPath() async {
        let temp = FileManager.default.temporaryDirectory
            .appendingPathComponent("ossec-fda-test-\(UUID().uuidString).txt")
        try? "ok".write(to: temp, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: temp) }

        let granting = DefaultPermissionService(fullDiskAccessProbePaths: [temp])
        let denying = DefaultPermissionService(
            fullDiskAccessProbePaths: [URL(fileURLWithPath: "/nonexistent/path")]
        )

        let grantedStatus = await granting.status(of: .fullDiskAccess)
        let deniedStatus = await denying.status(of: .fullDiskAccess)

        XCTAssertTrue(grantedStatus.isGranted)
        XCTAssertFalse(deniedStatus.isGranted)
    }

    func testScriptTreeIntegrityGrantedForRealRepository() async {
        // ScriptLocator's debug fallback resolves to the actual macos/ root
        // of this very repository because the test runs from there.
        let service = DefaultPermissionService()
        let status = await service.status(of: .scriptTreeIntegrity)
        XCTAssertTrue(
            status.isGranted,
            "Expected the repo's macos/ tree to satisfy the integrity check during tests."
        )
    }

    func testStatusesReturnsMapForAllRequirements() async {
        let service = DefaultPermissionService()
        let result = await service.statuses(of: PermissionRequirement.allCases)
        XCTAssertEqual(Set(result.keys), Set(PermissionRequirement.allCases))
    }

    // MARK: - Helpers

    private func systemAdminProbe() -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/id")
        process.arguments = ["-Gn"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        try? process.run()
        let data = (try? pipe.fileHandleForReading.readToEnd()) ?? Data()
        process.waitUntilExit()
        let raw = String(data: data, encoding: .utf8) ?? ""
        return raw.split(separator: " ").contains("admin")
    }
}
