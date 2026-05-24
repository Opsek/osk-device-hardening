import XCTest
import Domain
import DomainTesting
@testable import MDMFeature

@MainActor
final class MDMViewModelTests: XCTestCase {
    func testGeneratePopulatesLastResult() async {
        let generator = StubMDMGenerator()
        let expected = MDMGenerationResult(
            profile: .recommended,
            mobileconfigURL: URL(fileURLWithPath: "/tmp/recommended.mobileconfig"),
            generatedAt: Date(timeIntervalSince1970: 1_000)
        )
        generator.stubbedResult = expected
        let vm = MDMViewModel(generateProfile: GenerateMDMProfileUseCase(generator: generator))

        await vm.generate()

        XCTAssertEqual(vm.lastResult, expected)
        XCTAssertNil(vm.error)
        XCTAssertEqual(generator.lastRequestedProfile, .recommended)
    }

    func testGenerateForwardsSelectedProfile() async {
        let generator = StubMDMGenerator()
        let vm = MDMViewModel(generateProfile: GenerateMDMProfileUseCase(generator: generator))
        vm.selectedProfile = .paranoid

        await vm.generate()

        XCTAssertEqual(generator.lastRequestedProfile, .paranoid)
        XCTAssertEqual(vm.lastResult?.profile, .paranoid)
    }

    func testGenerateSurfacesErrorWithoutTouchingLastResult() async {
        let generator = StubMDMGenerator()
        generator.stubbedError = MDMGenerationError.scriptUnavailable
        let vm = MDMViewModel(generateProfile: GenerateMDMProfileUseCase(generator: generator))

        await vm.generate()

        XCTAssertNotNil(vm.error)
        XCTAssertNil(vm.lastResult)
        XCTAssertFalse(vm.isGenerating)
    }

    func testIsGeneratingFlipsAroundAwait() async {
        let generator = StubMDMGenerator()
        let vm = MDMViewModel(generateProfile: GenerateMDMProfileUseCase(generator: generator))

        XCTAssertFalse(vm.isGenerating)
        let task = Task { await vm.generate() }
        await task.value
        XCTAssertFalse(vm.isGenerating, "Flag must reset after generate finishes")
    }
}
