import Foundation
import Core
import Domain

/// Resolves the status of each `PermissionRequirement` against the local
/// system. All probes are read-only. They touch the filesystem, and the
/// admin probe runs `/usr/bin/id` and blocks until it exits. Call sites
/// should treat them as async.
public final class DefaultPermissionService: PermissionChecking {
    private let scriptLocator: ScriptLocator
    private let fullDiskAccessProbePaths: [URL]
    private let groupProbe: URL
    static let systemGroupProbe = URL(fileURLWithPath: "/usr/bin/id")
    private let logger = AppLogger(category: .permissions)

    public convenience init(
        scriptLocator: ScriptLocator = ScriptLocator(),
        fullDiskAccessProbePaths: [URL]? = nil
    ) {
        self.init(
            scriptLocator: scriptLocator,
            fullDiskAccessProbePaths: fullDiskAccessProbePaths ?? Self.defaultFullDiskAccessProbePaths(),
            groupProbe: Self.systemGroupProbe
        )
    }

    /// Internal so tests can run the normal process and parsing path with fixture groups.
    init(scriptLocator: ScriptLocator, fullDiskAccessProbePaths: [URL], groupProbe: URL) {
        self.scriptLocator = scriptLocator
        self.fullDiskAccessProbePaths = fullDiskAccessProbePaths
        self.groupProbe = groupProbe
    }

    /// Paths that can only be read with Full Disk Access. The TCC databases are
    /// the canonical choice: they always exist and `open()` on them is denied
    /// without FDA. The login user's DB first, then the system DB as a fallback.
    static func defaultFullDiskAccessProbePaths() -> [URL] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            home.appendingPathComponent("Library/Application Support/com.apple.TCC/TCC.db"),
            URL(fileURLWithPath: "/Library/Application Support/com.apple.TCC/TCC.db")
        ]
    }

    // MARK: - PermissionChecking

    public func status(of requirement: PermissionRequirement) async -> PermissionStatus {
        switch requirement {
        case .adminUser:
            return checkAdminUser()
        case .fullDiskAccess:
            return checkFullDiskAccess()
        case .scriptTreeIntegrity:
            return checkScriptTreeIntegrity()
        }
    }

    public func statuses(
        of requirements: [PermissionRequirement]
    ) async -> [PermissionRequirement: PermissionStatus] {
        var map: [PermissionRequirement: PermissionStatus] = [:]
        for requirement in requirements {
            map[requirement] = await status(of: requirement)
        }
        return map
    }

    // MARK: - Probes

    private func checkAdminUser() -> PermissionStatus {
        let groups = currentUserGroups()
        if groups.contains("admin") {
            return .granted
        }
        return .denied(settingsURL: URL(string: "x-apple.systempreferences:com.apple.preferences.users"))
    }

    private func checkFullDiskAccess() -> PermissionStatus {
        // Full Disk Access gates *reading* TCC-protected files. An access()-style
        // check (FileManager.isReadableFile) passes for a non-sandboxed app even
        // without FDA, so it can report a false "granted". Open and read a path
        // that strictly requires FDA instead. TCC blocks the open(), so a
        // successful read means the app holds FDA.
        if fullDiskAccessProbePaths.contains(where: Self.canReadProtectedFile) {
            return .granted
        }
        return .denied(settingsURL: URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        ))
    }

    /// True only if the file exists and the kernel allows opening and reading it.
    /// `FileHandle(forReadingFrom:)` throws when TCC denies the open, so a
    /// non-throwing open of a TCC-protected path means FDA is granted.
    static func canReadProtectedFile(at url: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        // The open() above already passed TCC. Read a byte as a final
        // confirmation. An empty file still means access was granted.
        _ = try? handle.read(upToCount: 1)
        return true
    }

    private func checkScriptTreeIntegrity() -> PermissionStatus {
        guard let root = scriptLocator.locateScriptTreeRoot() else {
            return .denied(settingsURL: nil)
        }
        let required = [
            "main.sh",
            "utils/common.sh",
            "utils/logging.sh",
            "utils/backup.sh",
            "modules/cis",
            "modules/internals",
            "config/profiles.conf"
        ]
        let fm = FileManager.default
        for relative in required {
            let path = root.appendingPathComponent(relative).path
            if !fm.fileExists(atPath: path) {
                logger.warning("Script tree integrity check failed for \(path)")
                return .denied(settingsURL: nil)
            }
        }
        return .granted
    }

    private func currentUserGroups() -> Set<String> {
        let process = Process()
        process.executableURL = groupProbe
        process.arguments = ["-Gn"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            logger.error("Failed to run id -Gn: \(error.localizedDescription)")
            return []
        }
        // The output is complete at its end. Do not wait for the exit too:
        // `waitUntilExit()` can miss it on a background thread and never return.
        let data = (try? pipe.fileHandleForReading.readToEnd()) ?? Data()
        guard let raw = String(data: data, encoding: .utf8) else { return [] }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return Set(trimmed.split(separator: " ").map(String.init))
    }
}
