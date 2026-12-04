import XCTest
import Domain
@testable import Data

final class DefaultShellExecutionServiceStreamTests: XCTestCase {
    /// A ✓ split across two pipe reads must arrive whole. The audit score is
    /// parsed from this stream (AW-H-04), so a dropped read drops rows.
    func testStreamKeepsACharacterSplitAcrossReads() async throws {
        let service = DefaultShellExecutionService()
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", #"printf '\342'; sleep 0.5; printf '\234\223 done\n'"#]
        )
        var stdout = ""
        for try await chunk in service.stream(invocation) {
            if case .stdout(let text) = chunk {
                stdout += text
            }
        }
        XCTAssertEqual(stdout, "\u{2713} done\n")
    }
}
