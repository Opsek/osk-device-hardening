import XCTest
@testable import Domain

final class AppSettingsMigrationTests: XCTestCase {
    func testCurrentVersionRoundTripsThroughMigration() throws {
        let original = AppSettings.default
        let data = try JSONEncoder().encode(original)

        let decoded = try AppSettings.decodeWithMigration(from: data)
        XCTAssertEqual(decoded, original)
    }

    func testMutatedCurrentVersionRoundTripsThroughMigration() throws {
        var original = AppSettings.default
        original.theme = .dark
        original.backupAskBeforeApply = false
        original.snapshotRetentionDays = 90

        let data = try JSONEncoder().encode(original)
        let decoded = try AppSettings.decodeWithMigration(from: data)
        XCTAssertEqual(decoded, original)
    }

    func testPayloadWithoutSchemaVersionIsTreatedAsV0AndMigrated() throws {
        // Encode the current shape, then strip schemaVersion from the JSON
        // to simulate a pre-migration write that predates the field.
        let original = AppSettings.default
        var dict = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(original), options: []
        ) as? [String: Any] ?? [:]
        dict.removeValue(forKey: "schemaVersion")
        let stripped = try JSONSerialization.data(withJSONObject: dict, options: [])

        let decoded = try AppSettings.decodeWithMigration(from: stripped)
        XCTAssertEqual(decoded.schemaVersion, AppSettings.currentSchemaVersion)
        // Every other field must survive the v0→v1 step unchanged.
        XCTAssertEqual(decoded.language, original.language)
        XCTAssertEqual(decoded.theme, original.theme)
        XCTAssertEqual(decoded.backupDefaultBehavior, original.backupDefaultBehavior)
    }

    func testFutureSchemaVersionThrowsUnsupported() throws {
        var dict = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(AppSettings.default), options: []
        ) as? [String: Any] ?? [:]
        dict["schemaVersion"] = AppSettings.currentSchemaVersion + 99
        let data = try JSONSerialization.data(withJSONObject: dict, options: [])

        XCTAssertThrowsError(try AppSettings.decodeWithMigration(from: data)) { error in
            guard case SettingsMigrationError.unsupportedSchemaVersion(let version) = error else {
                return XCTFail("Expected unsupportedSchemaVersion, got \(error)")
            }
            XCTAssertEqual(version, AppSettings.currentSchemaVersion + 99)
        }
    }

    func testGibberishPayloadThrowsDecodingError() {
        let garbage = Data([0x7B, 0xFF, 0xFE, 0x00, 0x7D])
        XCTAssertThrowsError(try AppSettings.decodeWithMigration(from: garbage))
    }
}
