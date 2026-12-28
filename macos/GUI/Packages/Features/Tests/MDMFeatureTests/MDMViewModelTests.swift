import SwiftUI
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

    func testProfileControlsStayOutsideTheScrollingList() async throws {
        let model = makeViewModel(generator: StubMDMGenerator())
        let screen = MDMView(viewModel: model)
        let host = NSHostingView(rootView: screen)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 802, height: 500),
                              styleMask: .borderless, backing: .buffered, defer: true)
        window.contentView = host
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()
        func findScrollView(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            return view.subviews.lazy.compactMap { findScrollView(in: $0) }.first
        }
        let scroll = try XCTUnwrap(findScrollView(in: host))
        let document = try XCTUnwrap(scroll.documentView)
        for _ in 0..<50 where document.frame.height == 0 {
            try await Task.sleep(nanoseconds: 10_000_000)
            host.layoutSubtreeIfNeeded()
        }
        XCTAssertGreaterThan(document.frame.height, scroll.contentSize.height)
        XCTAssertEqual(scroll.scrollerStyle, .legacy, "Overflow must be visible before the first scroll")
        XCTAssertFalse(try XCTUnwrap(scroll.verticalScroller).isHidden)
        let viewport = host.convert(scroll.bounds, from: scroll)
        let fixedHeight = host.isFlipped ? viewport.minY : host.bounds.maxY - viewport.maxY
        XCTAssertGreaterThanOrEqual(fixedHeight, 48, "The profile controls must stay above the scrolling list")
        XCTAssertGreaterThan(viewport.height, 250, "Keep room for rows in the smallest window")
    }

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
    }

    func testSelectStrictSelectsEveryPayload() {
        let vm = makeViewModel(generator: StubMDMGenerator())

        vm.selectStrict()

        XCTAssertEqual(vm.selectedPayloadIDs, MDMPayloadCatalog.allIDs)
        XCTAssertEqual(vm.mode, .strict)
    }

    func testTogglingAPayloadLandsInCustomMode() {
        let vm = makeViewModel(generator: StubMDMGenerator())
        let first = MDMPayloadCatalog.all[0].id

        vm.togglePayload(first)

        XCTAssertFalse(vm.selectedPayloadIDs.contains(first))
        XCTAssertEqual(vm.mode, .custom)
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
        ).subtracting(["io.opsek.hardening.autologin."])
        XCTAssertEqual(expectedPrefixes.count, 6)
        XCTAssertEqual(vm.selectedPayloadCount, expectedPrefixes.count)
        XCTAssertEqual(generator.lastRecommendedPrefixes, expectedPrefixes)
        XCTAssertEqual(generator.lastRequestedCustomPrefixes, expectedPrefixes)
        XCTAssertEqual(vm.lastResult?.profile, .custom)
        XCTAssertNil(vm.error)
    }

    func testAddingSharingKeepsRecommendedValuesAndRequiresConfirmation() async {
        let generator = StubMDMGenerator()
        let vm = makeViewModel(generator: generator)
        XCTAssertEqual(vm.selectedPayloadCount, 7)
        XCTAssertFalse(vm.requiresSharingConfirmation)
        vm.togglePayload("AirDrop, Siri + Handoff off")
        XCTAssertTrue(vm.requiresSharingConfirmation)
        XCTAssertEqual(vm.selectedPayloadCount, 9)
        await vm.generate()

        let shared = MDMPayloadCatalog.recommendedPrefixes
        XCTAssertEqual(generator.lastRecommendedPrefixes, shared)
        XCTAssertEqual(generator.lastRequestedCustomPrefixes, shared.union([
            "io.opsek.hardening.restrictions.", "io.opsek.hardening.sharing."
        ]))
        XCTAssertFalse(shared.contains("io.opsek.hardening.autologin."))
        XCTAssertTrue(shared.contains("io.opsek.hardening.login."))
        vm.togglePayload("AirDrop, Siri + Handoff off")
        XCTAssertFalse(vm.requiresSharingConfirmation)
    }

    func testMatchingAnotherPresetsRowsDoesNotSilentlySwitchValues() async {
        let generator = StubMDMGenerator()
        let vm = makeViewModel(generator: generator)
        for row in MDMPayloadCatalog.all where row.strictOnly { vm.togglePayload(row.id) }
        XCTAssertEqual(vm.mode, .custom)
        XCTAssertEqual(vm.selectedPayloadCount, 14)
        await vm.generate()
        XCTAssertEqual(generator.lastRecommendedPrefixes, MDMPayloadCatalog.recommendedPrefixes)

        vm.selectStrict()
        XCTAssertNil(vm.lastResult)
        XCTAssertEqual(vm.mode, .strict)
        XCTAssertEqual(vm.selectedPayloadCount, 15)
        XCTAssertTrue(vm.requiresSharingConfirmation)
        for row in MDMPayloadCatalog.all where row.strictOnly { vm.togglePayload(row.id) }
        XCTAssertEqual(vm.mode, .custom)
        XCTAssertEqual(vm.selectedPayloadCount, 8)
        await vm.generate()
        XCTAssertEqual(generator.lastRecommendedPrefixes, [])
        XCTAssertEqual(generator.lastRequestedCustomPrefixes, MDMPayloadCatalog.recommendedPrefixes.union([
            "io.opsek.hardening.autologin."
        ]))

        vm.selectRecommended()
        XCTAssertNil(vm.lastResult)
        XCTAssertEqual(vm.mode, .recommended)
        XCTAssertEqual(vm.selectedPayloadCount, 7)
    }

    func testEveryPolicyHasDetailsAndPresetSensitiveRowsReflectTheirValues() {
        for row in MDMPayloadCatalog.all {
            for strict in [false, true] {
                XCTAssertNotEqual(String(localized: row.localizedName(strictBase: strict)),
                                  String(localized: row.detail(strictBase: strict)))
            }
            if ["Password policy", "Screen lock", "Guest + auto-login off"].contains(row.name) {
                XCTAssertNotEqual(String(localized: row.detail(strictBase: false)),
                                  String(localized: row.detail(strictBase: true)))
            }
            if row.name == "Guest + auto-login off" {
                XCTAssertNotEqual(String(localized: row.localizedName(strictBase: false)),
                                  String(localized: row.localizedName(strictBase: true)))
            }
        }
    }

    func testInFlightGenerationFreezesBothPresetAndRowChanges() async {
        let generator = StubMDMGenerator()
        let vm = makeViewModel(generator: generator)
        generator.onGenerate = { [weak vm] in
            XCTAssertEqual(vm?.isGenerating, true)
            vm?.selectStrict()
            vm?.togglePayload("Gatekeeper")
        }
        await vm.generate()
        XCTAssertEqual(vm.mode, .recommended)
        XCTAssertEqual(vm.lastResult?.profile, .recommended)
        vm.selectStrict()
        XCTAssertNil(vm.lastResult)
        XCTAssertEqual(vm.mode, .strict)
    }

    func testFailedRegenerationClearsPreviousSuccessAndSelectionClearsError() async {
        let generator = StubMDMGenerator()
        let vm = makeViewModel(generator: generator)
        await vm.generate()
        XCTAssertNotNil(vm.lastResult)
        generator.stubbedError = MDMGenerationError.scriptUnavailable
        generator.onGenerate = { [weak vm] in XCTAssertNil(vm?.lastResult) }
        await vm.generate()
        XCTAssertNotNil(vm.error)
        XCTAssertNil(vm.lastResult)
        vm.togglePayload("Gatekeeper")
        XCTAssertNil(vm.error)
        XCTAssertEqual(vm.selectedPayloadCount, 6)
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

    func testGeneratorDiagnosticIsSeparateAndClearedOnSelectionChange() async {
        let generator = StubMDMGenerator()
        let detail = "The generator printed no profile."
        generator.stubbedError = MDMGenerationError.generationFailed(message: detail)
        let model = makeViewModel(generator: generator)
        await model.generate()
        XCTAssertNotNil(model.error)
        XCTAssertFalse(model.error?.contains(detail) ?? true)
        XCTAssertEqual(model.technicalDetail, detail)
        model.selectStrict()
        XCTAssertNil(model.technicalDetail)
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
