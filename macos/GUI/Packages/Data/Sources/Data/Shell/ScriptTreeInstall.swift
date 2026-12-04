import Foundation
import Domain

/// The root-owned copy of the hardening script tree that elevated runs use.
///
/// main.sh refuses to run as root from a tree another user can change, and the
/// tree the app ships (inside the app bundle, or a dev checkout) belongs to the
/// logged-in user. So every elevated command that runs from the installed tree
/// first copies the source tree there as root, in the same authorization:
/// copy into a root-owned staging directory, fix ownership and modes, then swap
/// it into place. The bytes main.sh sources are then root-owned for the whole
/// run, whatever happens to the source tree meanwhile.
public struct ScriptTreeInstall: Sendable, Equatable {
    /// Same location `install.sh` writes for command line use.
    public static let defaultInstalledRoot = URL(fileURLWithPath: "/Library/Opsek/macos", isDirectory: true)

    /// What main.sh sources, plus the installer. Entries missing from the
    /// source (the bundle carries no install.sh) are skipped.
    static let entries = ["main.sh", "install.sh", "utils", "modules", "checks", "config"]

    public let sourceRoot: URL
    public let installedRoot: URL

    public init(sourceRoot: URL, installedRoot: URL = Self.defaultInstalledRoot) {
        self.sourceRoot = sourceRoot
        self.installedRoot = installedRoot
    }

    /// Install configuration for the tree the default `ScriptLocator` finds,
    /// or nil when the app has no script tree at all.
    public static func fromDefaultLocator() -> ScriptTreeInstall? {
        ScriptLocator().locateScriptTreeRoot().map { ScriptTreeInstall(sourceRoot: $0) }
    }

    /// True when the invocation runs from the installed tree: its executable,
    /// working directory or an argument lies under `installedRoot`.
    public func isNeeded(for invocation: ScriptInvocation) -> Bool {
        let paths = [invocation.executable.path, invocation.workingDirectory?.path].compactMap { $0 }
            + invocation.arguments
        return paths.contains { isUnderInstalledRoot($0) }
    }

    /// POSIX sh that installs the tree as root. Joined with `; ` so it stays a
    /// single line inside the AppleScript string, and run under `set -e` so a
    /// failed copy stops the command that follows.
    public func installCommand() -> String {
        let quote = OsascriptEscaper.posixQuote
        let parent = installedRoot.deletingLastPathComponent().path
        let entryList = Self.entries.map(quote).joined(separator: " ")
        return [
            "set -e",
            "src=\(quote(sourceRoot.path))",
            "dst=\(quote(installedRoot.path))",
            "parent=\(quote(parent))",
            "/bin/mkdir -p \"$parent\"",
            "/usr/sbin/chown root:wheel \"$parent\"",
            "/bin/chmod 755 \"$parent\"",
            "stage=$(/usr/bin/mktemp -d \"$parent/.stage.XXXXXX\")",
            "/bin/mkdir \"$stage/tree\"",
            "for entry in \(entryList); do if [ -e \"$src/$entry\" ]; then /usr/bin/ditto --norsrc --noextattr --noqtn --noacl \"$src/$entry\" \"$stage/tree/$entry\"; fi; done",
            "/usr/bin/find \"$stage/tree\" \\( -name .DS_Store -o -name '._*' \\) -delete",
            // ditto copies a symbolic link as a link: the root-owned copy would
            // still point at a file the user can change. Refuse, like install.sh.
            "if [ -n \"$(/usr/bin/find \"$stage/tree\" -type l)\" ]; then /bin/rm -rf \"$stage\"; echo 'The script tree contains symbolic links, refusing to install it' >&2; exit 1; fi",
            "/usr/sbin/chown -R root:wheel \"$stage/tree\"",
            "/bin/chmod -R go-w \"$stage/tree\"",
            "if [ -e \"$dst\" ]; then /bin/mv \"$dst\" \"$stage/previous\"; fi",
            "/bin/mv \"$stage/tree\" \"$dst\"",
            "/bin/rm -rf \"$stage\""
        ].joined(separator: "; ")
    }

    /// Wraps an elevated shell command: install the tree, enter the working
    /// directory (which may not exist before the install), then run it.
    public func wrap(shellCommand: String, workingDirectory: URL?) -> String {
        var parts = [installCommand()]
        if let workingDirectory {
            parts.append("cd \(OsascriptEscaper.posixQuote(workingDirectory.path))")
        }
        parts.append(shellCommand)
        return parts.joined(separator: "; ")
    }

    private func isUnderInstalledRoot(_ path: String) -> Bool {
        let root = installedRoot.path
        return path == root || path.hasPrefix(root + "/")
    }
}
