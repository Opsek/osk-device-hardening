import XCTest
import Domain
import DomainTesting
@testable import MDMFeature

@MainActor
final class MDMViewModelTests: XCTestCase {
    private func makeViewModel(generator: StubMDMGenerator) -> MDMViewModel {
        MDMViewModel(generateProfile: GenerateMDMProfileUseCase(generator: generator))
    }

    // MARK: - Catalog contract

    func testCatalogCountsMatchTheProfileFlavors() {
        XCTAssertEqual(MDMPayloadCatalog.all.count, 13)
        XCTAssertEqual(MDMPayloadCatalog.recommendedIDs.count, 7)
        XCTAssertEqual(MDMPayloadCatalog.allIDs.count, 13)
    }

    func testCatalogPrefixesCoverTheParanoidPayloadsExactlyOnce() {
        let prefixes = MDMPayloadCatalog.all.flatMap(\.identifierPrefixes)

        // policies.sh emits 15 payload dictionaries for the paranoid
        // flavor. Two catalog rows carry two of them each.
        XCTAssertEqual(prefixes.count, 15)
        XCTAssertEqual(Set(prefixes).count, 15, "A prefix owned by two rows would double-select payloads")
        XCTAssertTrue(prefixes.allSatisfy { $0.hasPrefix("io.opsek.hardening.") && $0.hasSuffix(".") })
    }

    /// The catalog must list exactly the payloads policies.sh can emit. A row
    /// whose prefix the script never stamps shows a setting no profile
    /// enforces, and makes Custom generation fail ("Payloads missing").
    func testCatalogPrefixesMatchPoliciesScript() throws {
        // From macos/GUI/Packages/Features/Tests/MDMFeatureTests/ back to macos/.
        let macos = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let script = try String(contentsOf: macos.appendingPathComponent("modules/mdm/policies.sh"), encoding: .utf8)

        let regex = try NSRegularExpression(pattern: #"(io\.opsek\.hardening\.[a-z.]+\.)\$\(generate_uuid\)"#)
        let range = NSRange(script.startIndex..., in: script)
        let stamped = Set(regex.matches(in: script, range: range).compactMap {
            Range($0.range(at: 1), in: script).map { String(script[$0]) }
        })

        XCTAssertFalse(stamped.isEmpty, "Could not read any payload prefixes from policies.sh")
        XCTAssertEqual(Set(MDMPayloadCatalog.all.flatMap(\.identifierPrefixes)), stamped)
    }

    // MARK: - Selection and mode

    func testDefaultSelectionIsRecommended() {
        let vm = makeViewModel(generator: StubMDMGenerator())

        XCTAssertEqual(vm.selectedPayloadIDs, MDMPayloadCatalog.recommendedIDs)
        XCTAssertEqual(vm.mode, .recommended)
        XCTAssertEqual(vm.bundleID, "io.opsek.hardening.recommended")
    }

    func testSelectStrictSelectsEveryPayload() {
        let vm = makeViewModel(generator: StubMDMGenerator())

        vm.selectStrict()

        XCTAssertEqual(vm.selectedPayloadIDs, MDMPayloadCatalog.allIDs)
        XCTAssertEqual(vm.mode, .strict)
        XCTAssertEqual(vm.bundleID, "io.opsek.hardening.strict")
    }

    func testTogglingAPayloadLandsInCustomMode() {
        let vm = makeViewModel(generator: StubMDMGenerator())
        let first = MDMPayloadCatalog.all[0].id

        vm.togglePayload(first)

        XCTAssertFalse(vm.selectedPayloadIDs.contains(first))
        XCTAssertEqual(vm.mode, .custom)
        XCTAssertEqual(vm.bundleID, "io.opsek.hardening.custom")
        XCTAssertTrue(vm.canGenerate, "Custom selections generate through the app-side subset path")
    }

    func testToggleIsSymmetric() {
        let vm = makeViewModel(generator: StubMDMGenerator())
        let strictOnly = MDMPayloadCatalog.all.first(where: \.strictOnly)!.id

        vm.togglePayload(strictOnly)
        XCTAssertTrue(vm.selectedPayloadIDs.contains(strictOnly))
        vm.togglePayload(strictOnly)
        XCTAssertFalse(vm.selectedPayloadIDs.contains(strictOnly))
        XCTAssertEqual(vm.mode, .recommended)
    }

    // MARK: - Generation

    func testGeneratePopulatesLastResult() async {
        let generator = StubMDMGenerator()
        let expected = MDMGenerationResult(
            profile: .recommended,
            mobileconfigURL: URL(fileURLWithPath: "/tmp/recommended.mobileconfig"),
            generatedAt: Date(timeIntervalSince1970: 1_000)
        )
        generator.stubbedResult = expected
        let vm = makeViewModel(generator: generator)

        await vm.generate()

        XCTAssertEqual(vm.lastResult, expected)
        XCTAssertNil(vm.error)
        XCTAssertEqual(generator.lastRequestedProfile, .recommended)
    }

    func testStrictSelectionGeneratesTheParanoidFlavor() async {
        let generator = StubMDMGenerator()
        let vm = makeViewModel(generator: generator)
        vm.selectStrict()

        await vm.generate()

        XCTAssertEqual(generator.lastRequestedProfile, .paranoid)
        XCTAssertEqual(vm.lastResult?.profile, .paranoid)
    }

    func testCustomSelectionGeneratesTheSubset() async {
        let generator = StubMDMGenerator()
        let vm = makeViewModel(generator: generator)
        vm.togglePayload(MDMPayloadCatalog.all[0].id)

        await vm.generate()

        XCTAssertNil(generator.lastRequestedProfile, "Custom mode must not ask the script for a preset flavor")
        let expectedPrefixes = Set(
            MDMPayloadCatalog.all
                .filter { vm.selectedPayloadIDs.contains($0.id) }
                .flatMap(\.identifierPrefixes)
        )
        XCTAssertEqual(generator.lastRequestedCustomPrefixes, expectedPrefixes)
        XCTAssertEqual(vm.lastResult?.profile, .custom)
        XCTAssertNil(vm.error)
    }

    func testEmptySelectionCannotGenerate() async {
        let generator = StubMDMGenerator()
        let vm = makeViewModel(generator: generator)
        for payload in MDMPayloadCatalog.all where vm.selectedPayloadIDs.contains(payload.id) {
            vm.togglePayload(payload.id)
        }
        XCTAssertFalse(vm.canGenerate)

        await vm.generate()

        XCTAssertNil(generator.lastRequestedProfile)
        XCTAssertNil(generator.lastRequestedCustomPrefixes)
        XCTAssertNil(vm.lastResult)
    }

    func testSelectionChangeClearsLastResult() async {
        let generator = StubMDMGenerator()
        let vm = makeViewModel(generator: generator)
        await vm.generate()
        XCTAssertNotNil(vm.lastResult)

        vm.togglePayload(MDMPayloadCatalog.all[0].id)

        XCTAssertNil(vm.lastResult, "A stale result must not survive a selection change")
    }

    func testReselectingTheSamePresetKeepsTheResult() async {
        let generator = StubMDMGenerator()
        let vm = makeViewModel(generator: generator)
        await vm.generate()
        XCTAssertNotNil(vm.lastResult)

        vm.selectRecommended()

        XCTAssertNotNil(vm.lastResult, "No selection change happened, so the result stays")
    }

    func testGenerateSurfacesErrorWithoutTouchingLastResult() async {
        let generator = StubMDMGenerator()
        generator.stubbedError = MDMGenerationError.scriptUnavailable
        let vm = makeViewModel(generator: generator)

        await vm.generate()

        XCTAssertNotNil(vm.error)
        XCTAssertNil(vm.lastResult)
        XCTAssertFalse(vm.isGenerating)
    }

    func testIsGeneratingFlipsAroundAwait() async {
        let vm = makeViewModel(generator: StubMDMGenerator())

        XCTAssertFalse(vm.isGenerating)
        let task = Task { await vm.generate() }
        await task.value
        XCTAssertFalse(vm.isGenerating, "Flag must reset after generate finishes")
    }
}
