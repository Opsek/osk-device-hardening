import XCTest
import Domain
@testable import Data

/// Fakes the elevated osascript run of the streaming audit: records the
/// invocation, runs `beforeOutput` (to plant or write transcript files),
/// then emits the stubbed chunks the way osascript returns them.
final class ScriptedAuditShell: ShellExecuting, @unchecked Sendable {
    private(set) var lastInvocation: ScriptInvocation?
    var chunks: [ScriptOutputChunk] = []
    var result = ScriptResult(exitCode: 0, stdout: "", stderr: "", duration: .zero)
    var beforeOutput: (ScriptInvocation) async -> Void = { _ in }

    func run(_ invocation: ScriptInvocation) async throws -> ScriptResult {
        lastInvocation = invocation
        return result
    }

    func stream(_ invocation: ScriptInvocation) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        lastInvocation = invocation
        let chunks = chunks
        let beforeOutput = beforeOutput
        return AsyncThrowingStream { continuation in
            Task {
                await beforeOutput(invocation)
                for chunk in chunks { continuation.yield(chunk) }
                continuation.finish()
            }
        }
    }
}

final class DefaultSecurityAuditServiceTests: XCTestCase {
    private var scriptDir: URL!
    private var shell: ScriptedAuditShell!

    private let failRow = "[2026-11-13 10:00:00] [ERROR] ✗ CIS 2.6.1 - FileVault is disabled"
    private let forgedRow = "[2026-11-13 10:00:00] [SUCCESS] ✓ CIS 2.6.1 - FileVault is enabled"

    override func setUpWithError() throws {
        try super.setUpWithError()
        scriptDir = TestFixtures.directory
            .appendingPathComponent("ossec-audit-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scriptDir, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: scriptDir.appendingPathComponent("main.sh").path, contents: Data())
        shell = ScriptedAuditShell()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: scriptDir)
        try super.tearDownWithError()
    }

    private func makeService(tailerOwnerUID: uid_t = 0) -> DefaultSecurityAuditService {
        DefaultSecurityAuditService(
            shell: shell,
            scriptLocator: ScriptLocator(settings: nil, bundleURL: nil, debugFallbackURL: scriptDir),
            tailerOwnerUID: tailerOwnerUID,
            tailerFixture: scriptDir.appendingPathComponent("transcript/audit.log")
        )
    }

    private func collect(_ service: DefaultSecurityAuditService) async throws -> [AuditStreamEvent] {
        var events: [AuditStreamEvent] = []
        for try await event in service.auditStream() { events.append(event) }
        return events
    }

    /// The transcript directory named in the elevated command.
    private static func transcriptDirectory(in invocation: ScriptInvocation) -> URL? {
        guard let command = invocation.arguments.last,
              let range = command.range(of: #"/private/tmp/opsek-audit-[0-9A-F-]+"#, options: .regularExpression)
        else { return nil }
        return URL(fileURLWithPath: String(command[range]), isDirectory: true)
    }

    // MARK: - Elevated command

    func testElevatedCommandCreatesAFreshRootDirectoryAndExitsZero() async throws {
        shell.chunks = [.stdout("OPSEK_CHECKS_BEGIN\n\(failRow)\nOPSEK_CHECKS_END\n")]
        _ = try await collect(makeService())

        let invocation = try XCTUnwrap(shell.lastInvocation)
        XCTAssertTrue(invocation.elevated)
        XCTAssertEqual(invocation.executable.path, "/bin/sh")
        XCTAssertEqual(invocation.arguments.first, "-c")
        let command = try XCTUnwrap(invocation.arguments.last)
        let dir = try XCTUnwrap(Self.transcriptDirectory(in: invocation)).path

        XCTAssertTrue(command.contains("/bin/mkdir -m 0755 \(dir) || exit 1"), command)
        XCTAssertFalse(command.contains("mkdir -p"), "an existing path must make mkdir fail")
        XCTAssertTrue(command.contains("2>&1 | /usr/bin/tee \(dir)/audit.log"), command)
        XCTAssertTrue(command.contains("/bin/rm -rf \(dir); exit 0"), command)
        XCTAssertFalse(dir.hasPrefix(TestFixtures.directory.resolvingSymlinksInPath().path),
                       "the transcript must not live in the user's TMPDIR")
        XCTAssertFalse(dir.hasPrefix(TestFixtures.directory.path),
                       "the transcript must not live in the user's TMPDIR")
    }

    // MARK: - Final summary

    func testInterruptedAuditCannotPublishAPartialScore() async throws {
        for text in [
            forgedRow,
            "OPSEK_CHECKS_BEGIN\n\(forgedRow)",
            "\(forgedRow)\nOPSEK_CHECKS_END",
            "OPSEK_CHECKS_END\n\(forgedRow)\nOPSEK_CHECKS_BEGIN",
            "OPSEK_CHECKS_BEGIN\n\(forgedRow)\nOPSEK_CHECKS_END\nOPSEK_CHECKS_END",
            "OPSEK_CHECKS_BEGIN\n\(forgedRow)\nOPSEK_CHECKS_ENDING"
        ] {
            shell.result = ScriptResult(exitCode: 0, stdout: text, stderr: "", duration: .zero)
            do {
                _ = try await makeService().runAudit()
                XCTFail("Accepted an incomplete audit")
            } catch SecurityAuditError.scriptFailed { }

            shell.chunks = [.stdout(text), .stderr("OPSEK_CHECKS_END")]
            do {
                _ = try await collect(makeService())
                XCTFail("Accepted an incomplete audit stream")
            } catch SecurityAuditError.scriptFailed { }
        }
    }

    func testCompleteAuditWithFindingsAcceptsANonzeroCount() async throws {
        let output = "OPSEK_CHECKS_BEGIN\r\(failRow)\rOPSEK_CHECKS_END"
        shell.result = ScriptResult(exitCode: 1, stdout: output, stderr: "", duration: .zero)
        let summary = try await makeService().runAudit()
        XCTAssertEqual(summary.errorCount, 1)
        XCTAssertEqual(summary.successCount, 0)
    }

    func testFinalSummaryComesFromProcessOutputNotTheTranscriptFile() async throws {
        // A same-user process plants an all-pass transcript where the run
        // writes. osascript returns the real output with CR line endings.
        let directory = try makeTranscriptDir(mode: 0o755)
        try (forgedRow + "\n").write(to: directory.appendingPathComponent("audit.log"), atomically: false, encoding: .utf8)
        shell.chunks = [.stdout("OPSEK_CHECKS_BEGIN\r\(failRow)\rOPSEK_CHECKS_END\r")]

        let events = try await collect(makeService())

        let rows = events.compactMap { event -> SecurityCheckResult? in
            if case .row(let row) = event { return row } else { return nil }
        }
        XCTAssertTrue(rows.isEmpty, "a user-owned transcript must not feed live rows")
        guard case .finished(let summary) = events.last else {
            return XCTFail("expected a finished event, got \(events)")
        }
        XCTAssertEqual(summary.results.count, 1)
        XCTAssertEqual(summary.errorCount, 1)
        XCTAssertEqual(summary.successCount, 0)
    }

    func testTrustedTranscriptFeedsLiveRows() async throws {
        let directory = try makeTranscriptDir(mode: 0o755)
        try (failRow + "\n").write(to: directory.appendingPathComponent("audit.log"), atomically: false, encoding: .utf8)
        shell.beforeOutput = { _ in
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        shell.chunks = [.stdout("OPSEK_CHECKS_BEGIN\r\(failRow)\rOPSEK_CHECKS_END\r")]

        // The test plays root: the transcript is owned by the current user.
        let events = try await collect(makeService(tailerOwnerUID: getuid()))

        XCTAssertTrue(events.contains { if case .row = $0 { return true } else { return false } })
        guard case .finished(let summary) = events.last else {
            return XCTFail("expected a finished event, got \(events)")
        }
        XCTAssertEqual(summary.errorCount, 1)
    }

    func testRefusedDirectorySurfacesOsascriptError() async throws {
        shell.chunks = [.stderr("execution error: mkdir: /private/tmp/opsek-audit-X: File exists (1)")]

        do {
            _ = try await collect(makeService())
            XCTFail("expected the audit to fail")
        } catch SecurityAuditError.scriptFailed(_, let detail) {
            XCTAssertTrue(detail.contains("File exists"), detail)
        }
    }

    // MARK: - LogFileTailer

    private func makeTranscriptDir(mode: Int) throws -> URL {
        let dir = scriptDir.appendingPathComponent("transcript", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: dir.path)
        return dir
    }

    func testTailerReadsALockedDirectoryOwnedByTheExpectedUser() throws {
        let dir = try makeTranscriptDir(mode: 0o755)
        let file = dir.appendingPathComponent("audit.log")
        try (failRow + "\n").write(to: file, atomically: false, encoding: .utf8)

        let tailer = LogFileTailer(url: file, ownerUID: getuid())
        XCTAssertEqual(tailer.drainNewRows().count, 1)
    }

    func testTailerIgnoresADirectoryOwnedBySomeoneElse() throws {
        let dir = try makeTranscriptDir(mode: 0o755)
        let file = dir.appendingPathComponent("audit.log")
        try (forgedRow + "\n").write(to: file, atomically: false, encoding: .utf8)

        let tailer = LogFileTailer(url: file, ownerUID: 0)
        XCTAssertTrue(tailer.drainNewRows().isEmpty)
    }

    func testTailerIgnoresADirectoryWritableByOthers() throws {
        let dir = try makeTranscriptDir(mode: 0o777)
        let file = dir.appendingPathComponent("audit.log")
        try (forgedRow + "\n").write(to: file, atomically: false, encoding: .utf8)

        let tailer = LogFileTailer(url: file, ownerUID: getuid())
        XCTAssertTrue(tailer.drainNewRows().isEmpty)
    }

    func testTailerKeepsFollowingTheFileItOpened() throws {
        let dir = try makeTranscriptDir(mode: 0o755)
        let file = dir.appendingPathComponent("audit.log")
        try (failRow + "\n").write(to: file, atomically: false, encoding: .utf8)
        let tailer = LogFileTailer(url: file, ownerUID: getuid())
        XCTAssertEqual(tailer.drainNewRows().count, 1)

        // Replace the path with a forged file: the open handle still points
        // at the original one.
        try FileManager.default.removeItem(at: file)
        try (forgedRow + "\n").write(to: file, atomically: false, encoding: .utf8)
        XCTAssertTrue(tailer.drainNewRows().isEmpty)
    }

    func testLockedDirectoryCheckRejectsSymlinks() throws {
        let dir = try makeTranscriptDir(mode: 0o755)
        let link = scriptDir.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: dir)
        XCTAssertTrue(LogFileTailer.isLockedDirectory(dir.path, ownerUID: getuid()))
        XCTAssertFalse(LogFileTailer.isLockedDirectory(link.path, ownerUID: getuid()))
    }

    func testNormalizeLineEndingsTurnsCarriageReturnsIntoNewlines() {
        XCTAssertEqual(AuditTranscript.normalizeLineEndings("a\rb\r\nc\n"), "a\nb\nc\n")
    }
}
