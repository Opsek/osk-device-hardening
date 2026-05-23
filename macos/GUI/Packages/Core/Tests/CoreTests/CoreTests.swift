import XCTest
@testable import Core

final class CoreSmokeTests: XCTestCase {
    func testCorePackageBuilds() {
        // Sanity test: this build-and-run proves the Core target links.
        XCTAssertTrue(true)
    }
}
