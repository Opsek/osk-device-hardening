import XCTest
import Domain
@testable import Data

final class ScriptTreeInstallTests: XCTestCase {
    private let source = URL(fileURLWithPath: "/Applications/Opsek Hardening.app/Contents/Resources/macos", isDirectory: true)
    private var install: ScriptTreeInstall { ScriptTreeInstall(sourceRoot: source) }

    func testDefaultInstalledRootMatchesInstallScript() {
        XCTAssertEqual(ScriptTreeInstall.defaultInstalledRoot.path, "/Library/Opsek/macos")
    }

    // MARK: - isNeeded

    func testNeededWhenExecutableIsInstalledMainScript() {
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/Library/Opsek/macos/main.sh"),
            arguments: ["--checks-only"],
            elevated: true
        )
        XCTAssertTrue(install.isNeeded(for: invocation))
    }

    func testNeededWhenWorkingDirectoryIsInstalledRoot() {
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/bash"),
            arguments: ["-c", "printf %s 'abc' | /usr/bin/base64 -D | /bin/bash -s"],
            workingDirectory: URL(fileURLWithPath: "/Library/Opsek/macos"),
            elevated: true
        )
        XCTAssertTrue(install.isNeeded(for: invocation))
    }

    func testNotNeededForCommandsOutsideTheTree() {
        let restore = ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/bash"),
            arguments: ["/var/backups/macos_hardening/backup_20260101_010101/rollback_hardening_20260101_010101.sh"],
            elevated: true
        )
        let purge = ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/rm"),
            arguments: ["-rf", "/var/backups/macos_hardening/backup_20260101_010101"],
            elevated: true
        )
        XCTAssertFalse(install.isNeeded(for: restore))
        XCTAssertFalse(install.isNeeded(for: purge))
    }

    func testSiblingPathWithSamePrefixIsNotTheTree() {
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/Library/Opsek/macos-old/main.sh"),
            elevated: true
        )
        XCTAssertFalse(install.isNeeded(for: invocation))
    }

    // MARK: - Command text

    func testInstallCommandFixesOwnershipBeforeSwapping() {
        let command = install.installCommand()
        let chown = command.range(of: "/usr/sbin/chown -R root:wheel \"$stage/tree\"")
        let chmod = command.range(of: "/bin/chmod -R go-w \"$stage/tree\"")
        let swap = command.range(of: "/bin/mv \"$stage/tree\" \"$dst\"")
        XCTAssertNotNil(chown)
        XCTAssertNotNil(chmod)
        XCTAssertNotNil(swap)
        if let chown, let chmod, let swap {
            XCTAssertLessThan(chown.lowerBound, swap.lowerBound)
            XCTAssertLessThan(chmod.lowerBound, swap.lowerBound)
        }
        XCTAssertTrue(command.hasPrefix("set -e; "))
    }

    func testInstallCommandQuotesSourcePathWithSpaces() {
        XCTAssertTrue(install.installCommand().contains("src='/Applications/Opsek Hardening.app/Contents/Resources/macos'"))
    }

    func testInstallCommandIsSingleLine() {
        XCTAssertFalse(install.installCommand().contains("\n"))
    }

    func testWrapInstallsThenEntersWorkingDirectoryThenRuns() {
        let wrapped = install.wrap(
            shellCommand: "/Library/Opsek/macos/main.sh --yes",
            workingDirectory: URL(fileURLWithPath: "/Library/Opsek/macos")
        )
        XCTAssertTrue(wrapped.hasPrefix(install.installCommand()))
        XCTAssertTrue(wrapped.hasSuffix("; cd /Library/Opsek/macos; /Library/Opsek/macos/main.sh --yes"))
    }

    // MARK: - Behavior of the install command

    /// Runs the install command unprivileged against temp directories. Only
    /// the chown to root is neutralised. Copy, cleanup, mode fix and swap run
    /// for real.
    func testInstallCommandCopiesTreeAndReplacesPreviousCopy() throws {
        let fm = FileManager.default
        let base = TestFixtures.directory.appendingPathComponent("opsek-install-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: base) }
        let src = base.appendingPathComponent("src dir")
        let dst = base.appendingPathComponent("Opsek/macos")
        try fm.createDirectory(at: src.appendingPathComponent("utils"), withIntermediateDirectories: true)
        try fm.createDirectory(at: src.appendingPathComponent("modules/cis"), withIntermediateDirectories: true)
        try fm.createDirectory(at: src.appendingPathComponent("GUI"), withIntermediateDirectories: true)
        try "#!/bin/bash\necho new\n".write(to: src.appendingPathComponent("main.sh"), atomically: true, encoding: .utf8)
        try "x".write(to: src.appendingPathComponent("utils/common.sh"), atomically: true, encoding: .utf8)
        try "y".write(to: src.appendingPathComponent("modules/cis/system.sh"), atomically: true, encoding: .utf8)
        try "junk".write(to: src.appendingPathComponent("modules/.DS_Store"), atomically: true, encoding: .utf8)
        try "gui".write(to: src.appendingPathComponent("GUI/App.swift"), atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o666], ofItemAtPath: src.appendingPathComponent("utils/common.sh").path)

        // A previous install with a stale file that must not survive.
        try fm.createDirectory(at: dst.appendingPathComponent("utils"), withIntermediateDirectories: true)
        try "old".write(to: dst.appendingPathComponent("utils/stale.sh"), atomically: true, encoding: .utf8)

        let command = ScriptTreeInstall(sourceRoot: src, installedRoot: dst)
            .installCommand()
            .replacingOccurrences(of: "/usr/sbin/chown ", with: ": ")
        let process = Process()
        process.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "TMPDIR": TestFixtures.directory.path]
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", command]
        try process.run()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)

        XCTAssertEqual(try String(contentsOf: dst.appendingPathComponent("main.sh"), encoding: .utf8), "#!/bin/bash\necho new\n")
        XCTAssertTrue(fm.fileExists(atPath: dst.appendingPathComponent("modules/cis/system.sh").path))
        XCTAssertFalse(fm.fileExists(atPath: dst.appendingPathComponent("utils/stale.sh").path))
        XCTAssertFalse(fm.fileExists(atPath: dst.appendingPathComponent("modules/.DS_Store").path))
        XCTAssertFalse(fm.fileExists(atPath: dst.appendingPathComponent("GUI").path))
        XCTAssertFalse(fm.fileExists(atPath: dst.appendingPathComponent("install.sh").path))

        let mode = try fm.attributesOfItem(atPath: dst.appendingPathComponent("utils/common.sh").path)[.posixPermissions] as? Int
        XCTAssertEqual((mode ?? 0) & 0o022, 0, "group and other write bits must be cleared")

        let leftovers = try fm.contentsOfDirectory(atPath: dst.deletingLastPathComponent().path)
        XCTAssertEqual(leftovers, ["macos"], "the staging directory must be removed")
    }

    /// A symbolic link in the source tree would survive the copy and keep
    /// pointing at a file the user can change. The install must refuse it,
    /// leave the previous copy in place and remove its staging directory.
    func testInstallCommandRefusesSymbolicLinks() throws {
        let fm = FileManager.default
        let base = TestFixtures.directory.appendingPathComponent("opsek-install-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: base) }
        let src = base.appendingPathComponent("src")
        let dst = base.appendingPathComponent("Opsek/macos")
        try fm.createDirectory(at: src.appendingPathComponent("utils"), withIntermediateDirectories: true)
        try "#!/bin/bash\n".write(to: src.appendingPathComponent("main.sh"), atomically: true, encoding: .utf8)
        let outside = base.appendingPathComponent("evil.sh")
        try "id\n".write(to: outside, atomically: true, encoding: .utf8)
        try fm.createSymbolicLink(at: src.appendingPathComponent("utils/logging.sh"), withDestinationURL: outside)

        try fm.createDirectory(at: dst.appendingPathComponent("utils"), withIntermediateDirectories: true)
        try "previous".write(to: dst.appendingPathComponent("utils/logging.sh"), atomically: true, encoding: .utf8)

        let command = ScriptTreeInstall(sourceRoot: src, installedRoot: dst)
            .installCommand()
            .replacingOccurrences(of: "/usr/sbin/chown ", with: ": ")
        let process = Process()
        process.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "TMPDIR": TestFixtures.directory.path]
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", command]
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()

        XCTAssertNotEqual(process.terminationStatus, 0)
        XCTAssertEqual(
            try String(contentsOf: dst.appendingPathComponent("utils/logging.sh"), encoding: .utf8),
            "previous",
            "the previous copy must stay in place"
        )
        let leftovers = try fm.contentsOfDirectory(atPath: dst.deletingLastPathComponent().path)
        XCTAssertEqual(leftovers, ["macos"], "the staging directory must be removed")
    }
}
