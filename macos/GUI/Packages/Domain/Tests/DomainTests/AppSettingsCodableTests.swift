import XCTest
@testable import Domain

final class AppSettingsCodableTests: XCTestCase {
    func testDefaultRoundTrip() throws {
        let original = AppSettings.default
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        let data = try encoder.encode(original)
        let decoded = try decoder.decode(AppSettings.self, from: data)

        XCTAssertEqual(decoded, original)
    }

    func testMutatedRoundTrip() throws {
        var settings = AppSettings.default
        settings.language = .french
        settings.theme = .dark
        settings.backupAskBeforeApply = false
        settings.backupDefaultBehavior = .skipSnapshot

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)

        XCTAssertEqual(decoded, settings)
        XCTAssertEqual(decoded.language, .french)
    }

    func testLegacyPathOverridesDecodeAndAreDropped() throws {
        // Blobs written before AW-H-05 carry the two path overrides. They
        // must still load, and the paths must not survive a re-encode.
        var object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(AppSettings.default)) as? [String: Any]
        )
        object["scriptPathOverride"] = "file:///tmp/evil/main.sh"
        object["backupRootOverride"] = "file:///tmp/evil/"
        let legacy = try JSONSerialization.data(withJSONObject: object)

        let decoded = try AppSettings.decodeWithMigration(from: legacy)
        XCTAssertEqual(decoded, AppSettings.default)

        let reencoded = try XCTUnwrap(String(data: JSONEncoder().encode(decoded), encoding: .utf8))
        XCTAssertFalse(reencoded.contains("Override"))
    }

    func testSchemaVersionIsCurrentByDefault() {
        XCTAssertEqual(AppSettings.default.schemaVersion, AppSettings.currentSchemaVersion)
    }

    func testLanguageAvailabilityFlags() {
        XCTAssertTrue(LanguageCode.english.isAvailable)
        XCTAssertTrue(LanguageCode.french.isAvailable)
        XCTAssertTrue(LanguageCode.spanish.isAvailable)
        XCTAssertTrue(LanguageCode.portuguese.isAvailable)
        XCTAssertTrue(LanguageCode.german.isAvailable)
        XCTAssertEqual(LanguageCode.allCases.map(\.rawValue), ["en", "fr", "es", "pt", "de"])
    }

    func testScriptProfileCLIFlag() {
        XCTAssertNil(ScriptProfile.recommended.cliFlag)
        XCTAssertEqual(ScriptProfile.paranoid.cliFlag, "--paranoid")
    }
}
