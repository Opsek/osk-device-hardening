import XCTest
@testable import Localization

final class LocalizationCatalogTests: XCTestCase {
    private struct Catalog: Decodable {
        let sourceLanguage: String
        let strings: [String: CatalogEntry]
    }

    private struct CatalogEntry: Decodable {
        let localizations: [String: Localization]?
    }

    private struct Localization: Decodable {
        let stringUnit: StringUnit?
    }

    private struct StringUnit: Decodable {
        let value: String
        let state: String?
    }

    private func loadCatalog() throws -> Catalog {
        // Xcode may compile the catalog into .strings resources.
        let source = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/Localization/Resources/Localizable.xcstrings")
        let url = Bundle.module.url(forResource: "Localizable", withExtension: "xcstrings") ?? source
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(Catalog.self, from: data)
    }

    func testSourceLanguageIsEnglish() throws {
        let catalog = try loadCatalog()
        XCTAssertEqual(catalog.sourceLanguage, "en")
    }

    func testEveryRegisteredKeyExistsInCatalog() throws {
        let catalog = try loadCatalog()
        for key in LocalizedKeyRegistry.allKeys {
            XCTAssertNotNil(
                catalog.strings[key],
                "Key '\(key)' is declared in LocalizedKeyRegistry but missing from Localizable.xcstrings"
            )
        }
    }

    func testCatalogHasNoOrphanKeys() throws {
        let catalog = try loadCatalog()
        let catalogKeys = Set(catalog.strings.keys)
        let registryKeys = Set(LocalizedKeyRegistry.allKeys)
        let orphans = catalogKeys.subtracting(registryKeys)
        XCTAssertTrue(
            orphans.isEmpty,
            "Catalog contains keys not referenced by LocalizedKeyRegistry: \(orphans.sorted())"
        )
    }


    func testEveryKeyHasAllSupportedTranslations() throws {
        let catalog = try loadCatalog()
        let required = ["en", "fr", "es", "pt", "de"]
        for (key, entry) in catalog.strings {
            for locale in required {
                let value = entry.localizations?[locale]?.stringUnit?.value
                XCTAssertNotNil(value, "Missing \(locale) translation for key '\(key)'")
                XCTAssertFalse(value?.isEmpty == true, "Empty \(locale) translation for key '\(key)'")
            }
        }
    }

    func testEveryKeyHasEnglishTranslation() throws {
        let catalog = try loadCatalog()
        for (key, entry) in catalog.strings {
            let englishValue = entry.localizations?["en"]?.stringUnit?.value
            XCTAssertNotNil(englishValue, "Missing English translation for key '\(key)'")
            XCTAssertFalse(englishValue?.isEmpty == true, "Empty English translation for key '\(key)'")
        }
    }

    func testLanguageOverrideWritesAndReadsBackKey() {
        let suite = "io.opsek.hardening.tests.lang.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)

        LanguageOverride.apply("fr", defaults: defaults)
        XCTAssertEqual(LanguageOverride.current(defaults: defaults), "fr")

        LanguageOverride.apply("de", defaults: defaults)
        XCTAssertEqual(LanguageOverride.current(defaults: defaults), "de")

        // After `clear`, the suite's own `AppleLanguages` entry is gone, but
        // UserDefaults falls back to `NSGlobalDomain` on macOS. The returned
        // value can be a system language rather than nil. The test only
        // requires that it differs from the last applied override.
        LanguageOverride.clear(defaults: defaults)
        XCTAssertNotEqual(LanguageOverride.current(defaults: defaults), "de")

        defaults.removePersistentDomain(forName: suite)
    }
}
