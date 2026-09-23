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
        settings.scriptPathOverride = URL(fileURLWithPath: "/opt/custom/main.sh")

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)

        XCTAssertEqual(decoded, settings)
        XCTAssertEqual(decoded.language, .french)
        XCTAssertEqual(decoded.scriptPathOverride?.path, "/opt/custom/main.sh")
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
