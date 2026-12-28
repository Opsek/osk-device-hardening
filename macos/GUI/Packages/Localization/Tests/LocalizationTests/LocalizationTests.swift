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

    func testFrenchModuleAndPermissionGuidanceIsTranslated() throws {
        let catalog = try loadCatalog()
        let modules = catalog.strings.keys.filter { $0.hasPrefix("modules.item.") }
        XCTAssertEqual(modules.count, 120)
        for key in modules + ["permissions.diskReason", "permissions.diskToggle", "permissions.adminStep"] {
            let entry = try XCTUnwrap(catalog.strings[key]?.localizations)
            XCTAssertNotEqual(entry["fr"]?.stringUnit?.value, entry["en"]?.stringUnit?.value, key)
        }
    }

    func testModulesAndMDMUseTheSameProfileNamesInEveryLanguage() throws {
        let strings = try loadCatalog().strings
        for lang in ["en", "fr", "es", "pt", "de"] {
            for preset in ["recommended", "strict", "custom"] {
                let key = "preset." + preset
                let name = try XCTUnwrap(strings["modules." + key]?.localizations?[lang]?.stringUnit?.value)
                XCTAssertEqual(strings["mdm." + key]?.localizations?[lang]?.stringUnit?.value, name, lang)
            }
        }
    }

    func testAppIdentityMatchesTheWindowTitle() {
        XCTAssertEqual(L.Settings.Updates.productName.key, L.App.title.key)
        XCTAssertEqual(L.MenuBar.accessibilityDescription.key, L.App.title.key)
    }

    func testSettingsIntroDoesNotAdvertiseBackupControls() throws {
        let catalog = try loadCatalog()
        let intros = try XCTUnwrap(catalog.strings["root.introSettings"]?.localizations)
        for (locale, term) in ["en": "backup", "fr": "sauvegarde", "es": "copias de seguridad",
                               "pt": "backup", "de": "Sicherungsoptionen"] {
            let intro = try XCTUnwrap(intros[locale]?.stringUnit?.value)
            XCTAssertFalse(intro.localizedCaseInsensitiveContains(term), locale)
        }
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

    func testAppDeclaresEveryCatalogLanguage() throws {
        let gui = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { url, _ in url.deletingLastPathComponent() }
        let plist = try Data(contentsOf: gui.appendingPathComponent("App/Resources/Info.plist"))
        let info = try XCTUnwrap(PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any])
        let expected = Set(try loadCatalog().strings.values.flatMap { $0.localizations?.keys.map { $0 } ?? [] })
        let declared = try XCTUnwrap(info["CFBundleLocalizations"] as? [String])
        XCTAssertEqual(Set(declared), expected)
        let project = try String(contentsOf: gui.appendingPathComponent("project.yml"), encoding: .utf8)
        XCTAssertTrue(project.contains("CFBundleLocalizations: [\(declared.joined(separator: ", "))]"))
    }

    func testTranslationsPreserveFormatArgumentsAndAreComplete() throws {
        let format = try NSRegularExpression(pattern: #"%((\d+)\$)?\d*(\.\d+)?(ll|l|z)?[a-zA-Z%@]"#)
        func tokens(_ text: String) -> [String] {
            format.matches(in: text, range: NSRange(text.startIndex..., in: text))
                .map { (text as NSString).substring(with: $0.range) }
        }
        for (key, entry) in try loadCatalog().strings {
            let translations = try XCTUnwrap(entry.localizations)
            let source = try XCTUnwrap(translations["en"]?.stringUnit?.value)
            for (locale, value) in translations {
                let unit = try XCTUnwrap(value.stringUnit)
                XCTAssertEqual(unit.state, "translated", "\(key) in \(locale)")
                XCTAssertFalse(unit.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, key)
                XCTAssertEqual(tokens(unit.value), tokens(source), "\(key) in \(locale)")
            }
        }
    }

    func testRestoreAndProfileCopyUsesLocalTerms() throws {
        let strings = try loadCatalog().strings
        for locale in ["fr", "es", "pt", "de"] {
            func value(_ key: String) throws -> String {
                try XCTUnwrap(strings[key]?.localizations?[locale]?.stringUnit?.value, key)
            }
            XCTAssertFalse(try value("snapshots.kind.beforeRecommended").contains("Recommended"), locale)
            XCTAssertFalse(try value("snapshots.purge.message.one").contains(" 1 "), locale)
            XCTAssertEqual(try value("modules.strictGate.placeholder"), "STRICT")
            XCTAssertTrue(try value("modules.strictGate.typePrompt").contains("STRICT"))
            for key in ["modules.item.fix_system_permissions.summary", "modules.item.check_application_permissions.summary"] {
                let english = try XCTUnwrap(strings[key]?.localizations?["en"]?.stringUnit?.value)
                for path in ["/System", "/Library", "/Applications", "/System/Applications"] where english.contains(path) {
                    XCTAssertTrue(try value(key).contains(path), "\(key) in \(locale) misses \(path)")
                }
            }
        }
    }

    func testPortugueseAccountTerms() throws {
        let strings = try loadCatalog().strings
        let location = strings["dashboard.locationUsers"]?.localizations?["pt"]?.stringUnit?.value
        XCTAssertEqual(location, "Utilizadores e Grupos")
        let explanation = try XCTUnwrap(strings["dashboard.whyAdmin"]?.localizations?["pt"]?.stringUnit?.value)
        XCTAssertTrue(explanation.contains("todos os utilizadores"))
    }

    func testLanguageOverrideWritesAndReadsBackKey() {
        let suite = "io.opsek.hardening.tests.lang.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)

        let inherited = LanguageOverride.current(defaults: defaults)
        LanguageOverride.apply("fr", defaults: defaults)
        XCTAssertEqual(LanguageOverride.current(defaults: defaults), "fr")

        LanguageOverride.apply("de", defaults: defaults)
        XCTAssertEqual(LanguageOverride.current(defaults: defaults), "de")

        // A German system can legitimately return "de" after removal.
        // Verify the exact scope of the override, including its initial value.
        let key = LanguageOverride.appleLanguagesKey
        XCTAssertEqual(defaults.persistentDomain(forName: suite)?[key] as? [String], ["de"])
        LanguageOverride.clear(defaults: defaults)
        XCTAssertNil(defaults.persistentDomain(forName: suite)?[key])
        XCTAssertEqual(LanguageOverride.current(defaults: defaults), inherited)

        defaults.removePersistentDomain(forName: suite)
    }
}
