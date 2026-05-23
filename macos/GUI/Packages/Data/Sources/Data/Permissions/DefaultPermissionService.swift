import Foundation
import Core
import Domain

/// Resolves the status of each `PermissionRequirement` against the local
/// system. All probes are read-only and non-blocking; they may still touch
/// the filesystem so call sites should treat them as async.
public final class DefaultPermissionService: PermissionChecking {
    private let scriptLocator: ScriptLocator
    private let fullDiskAccessProbePath: URL
    private let logger = AppLogger(category: .permissions)

    public init(
        scriptLocator: ScriptLocator = ScriptLocator(),
        fullDiskAccessProbePath: URL = URL(fileURLWithPath: "/var/log/install.log")
    ) {
        self.scriptLocator = scriptLocator
        self.fullDiskAccessProbePath = fullDiskAccessProbePath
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
        return .denied(remediation: Self.adminUserRemediation)
    }

    private func checkFullDiskAccess() -> PermissionStatus {
        // FileManager.isReadableFile returns false for paths protected by TCC
        // when the calling app lacks Full Disk Access. /var/log/install.log
        // exists on every macOS install and is one of those protected paths.
        if FileManager.default.isReadableFile(atPath: fullDiskAccessProbePath.path) {
            return .granted
        }
        return .denied(remediation: Self.fullDiskAccessRemediation)
    }

    private func checkScriptTreeIntegrity() -> PermissionStatus {
        guard let root = scriptLocator.locateScriptTreeRoot() else {
            return .denied(remediation: Self.scriptTreeRemediation(root: nil))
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
                return .denied(remediation: Self.scriptTreeRemediation(root: root))
            }
        }
        return .granted
    }

    private func currentUserGroups() -> Set<String> {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/id")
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
        let data = (try? pipe.fileHandleForReading.readToEnd()) ?? Data()
        process.waitUntilExit()
        guard let raw = String(data: data, encoding: .utf8) else { return [] }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return Set(trimmed.split(separator: " ").map(String.init))
    }

    // MARK: - Static remediations

    static let adminUserRemediation = PermissionRemediation(
        title: "Administrator account required",
        explanation: "Hardening actions modify system settings that only members of the admin group can change.",
        steps: [
            "Open System Settings > Users & Groups.",
            "Select your account and toggle 'Allow this user to administer this computer'.",
            "Log out and back in for the change to take effect."
        ],
        openSettingsURL: URL(string: "x-apple.systempreferences:com.apple.preferences.users")
    )

    static let fullDiskAccessRemediation = PermissionRemediation(
        title: "Full Disk Access required",
        explanation: "Reading hardening logs and backup snapshots requires Full Disk Access for OPSEK Security.",
        steps: [
            "Open System Settings > Privacy & Security > Full Disk Access.",
            "Click '+' and add OPSEK Security.app.",
            "Quit and relaunch OPSEK Security."
        ],
        openSettingsURL: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
    )

    static func scriptTreeRemediation(root: URL?) -> PermissionRemediation {
        let location = root?.path ?? "unknown"
        return PermissionRemediation(
            title: "Hardening scripts not found",
            explanation: "OPSEK Security expects the macOS hardening scripts at \(location). The folder is missing or incomplete.",
            steps: [
                "Re-download the OPSEK security repository.",
                "Ensure the GUI app is launched from inside the repository (dev) or that the scripts ship inside the app bundle (release).",
                "Use Settings > Advanced > Script path override to point to a custom location."
            ],
            openSettingsURL: nil
        )
    }
}
