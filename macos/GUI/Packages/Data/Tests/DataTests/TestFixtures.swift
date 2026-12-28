import Darwin
import Foundation

/// XCTest can replace TMPDIR before loading this bundle. Respect an existing
/// project scratch directory even when the runner changes the environment.
enum TestFixtures {
    static let directory: URL = {
        var root = URL(fileURLWithPath: #filePath, isDirectory: false).deletingLastPathComponent()
        for component in ["DataTests", "Tests", "Data", "Packages", "GUI", "macos"] {
            precondition(root.lastPathComponent == component, "Unexpected test source location")
            root.deleteLastPathComponent()
        }
        let scratch = root.appendingPathComponent("__tmp", isDirectory: true)
        var metadata = stat()
        guard lstat(scratch.path, &metadata) == 0 else {
            precondition(errno == ENOENT, "Could not inspect the project scratch directory")
            return FileManager.default.temporaryDirectory
        }
        precondition((metadata.st_mode & S_IFMT) == S_IFDIR, "Expected a real scratch directory")
        return scratch
    }()
}
