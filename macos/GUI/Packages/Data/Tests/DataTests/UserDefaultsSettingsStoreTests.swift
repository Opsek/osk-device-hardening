import XCTest
import Domain
@testable import Data

final class UserDefaultsSettingsStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var store: UserDefaultsSettingsStore!

    override func setUpWithError() throws {
        try super.setUpWithError()
        suiteName = "io.opsek.ossecurity.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        defaults.removePersistentDomain(forName: suiteName)
        store = UserDefaultsSettingsStore(defaults: defaults)
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        try super.tearDownWithError()
    }

    func testLoadReturnsDefaultsWhenNothingStored() async {
        let loaded = await store.load()
        XCTAssertEqual(loaded, .default)
    }

    func testSaveThenLoadRoundTrip() async throws {
        var settings = AppSettings.default
        settings.theme = .dark
        settings.backupAskBeforeApply = false
        settings.backupDefaultBehavior = .skipSnapshot
        settings.snapshotRetentionDays = 14

        try await store.save(settings)
        let loaded = await store.load()
        XCTAssertEqual(loaded, settings)
    }

    func testSaveOverwritesPreviousValue() async throws {
        var first = AppSettings.default
        first.theme = .light
        try await store.save(first)

        var second = AppSettings.default
        second.theme = .dark
        try await store.save(second)

        let loaded = await store.load()
        XCTAssertEqual(loaded.theme, .dark)
    }

    func testObserveEmitsCurrentValueImmediately() async throws {
        var settings = AppSettings.default
        settings.theme = .dark
        try await store.save(settings)

        var iterator = store.observe().makeAsyncIterator()
        let firstEmission = await iterator.next()
        XCTAssertEqual(firstEmission?.theme, .dark)
    }

    func testObserveReceivesUpdatesAfterSave() async throws {
        let stream = store.observe()
        var iterator = stream.makeAsyncIterator()

        // First emission is the current value (defaults, since we haven't saved yet).
        _ = await iterator.next()

        var updated = AppSettings.default
        updated.theme = .light
        try await store.save(updated)

        let secondEmission = await iterator.next()
        XCTAssertEqual(secondEmission?.theme, .light)
    }

    func testCorruptedDataFallsBackToDefaults() async throws {
        // Write garbage under the storage key, then verify load returns defaults.
        defaults.set(Data([0xFF, 0x00, 0xAB]), forKey: UserDefaultsSettingsStore.storageKey)
        let loaded = await store.load()
        XCTAssertEqual(loaded, .default)
    }
}
