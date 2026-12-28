import XCTest
import Domain
@testable import Data

final class DefaultPermissionServiceTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = TestFixtures.directory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        defer { directory = nil }
        if let directory { try FileManager.default.removeItem(at: directory) }
        try super.tearDownWithError()
    }

    func testAdminUserStatusIsConsistentWithIdGroups() async throws {
        XCTAssertEqual(DefaultPermissionService.systemGroupProbe.path, "/usr/bin/id")
        for (groups, expected) in [("staff admin everyone", true), ("staff admin", true),
                                   ("staff adminhelper", false), ("staff", false), ("", false)] {
            let service = try makeService(groups: groups)
            let status = await service.status(of: .adminUser)
            XCTAssertEqual(status.isGranted, expected, groups)
            if case .denied(let remediation) = status {
                XCTAssertEqual(remediation.title, DefaultPermissionService.adminUserRemediation.title)
            }
        }
    }

    func testFullDiskAccessProbeUsesInjectedPath() async throws {
        let temp = directory.appendingPathComponent("readable")
        try "ok".write(to: temp, atomically: true, encoding: .utf8)
        let missing = directory.appendingPathComponent("missing")
        let granting = try makeService(paths: [missing, temp])
        let denying = try makeService(paths: [missing])

        let grantedStatus = await granting.status(of: .fullDiskAccess)
        let deniedStatus = await denying.status(of: .fullDiskAccess)

        XCTAssertTrue(grantedStatus.isGranted)
        XCTAssertFalse(deniedStatus.isGranted)
    }

    func testScriptTreeIntegrityGrantedForRealRepository() async throws {
        let service = try makeService()
        let status = await service.status(of: .scriptTreeIntegrity)
        XCTAssertTrue(status.isGranted, "Expected the repository's script tree to satisfy the integrity check.")
    }

    func testStatusesReturnsMapForAllRequirements() async throws {
        let service = try makeService(groups: "staff admin", paths: [directory.appendingPathComponent("missing")])
        let result = await service.statuses(of: PermissionRequirement.allCases)
        XCTAssertEqual(Set(result.keys), Set(PermissionRequirement.allCases))
        XCTAssertEqual(result[.fullDiskAccess]?.isGranted, false)
        XCTAssertEqual(result[.adminUser]?.isGranted, true)
        XCTAssertEqual(result[.scriptTreeIntegrity]?.isGranted, true)
    }

    /// Run the normal group query with known output. The fixture accepts only id's expected arguments.
    private func makeService(groups: String = "staff", paths: [URL] = []) throws -> DefaultPermissionService {
        let probe = directory.appendingPathComponent("id")
        let script = """
        #!/bin/sh
        [ "$#" = 1 ] && [ "$1" = "-Gn" ] || exit 1
        printf '%s\\n' '\(groups)'
        """
        try script.write(to: probe, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: probe.path)
        return DefaultPermissionService(
            scriptLocator: ScriptLocator(bundleURL: nil),
            fullDiskAccessProbePaths: paths,
            groupProbe: probe
        )
    }
}
