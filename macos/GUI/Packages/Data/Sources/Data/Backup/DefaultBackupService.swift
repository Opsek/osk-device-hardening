import Foundation
import Core
import Domain

/// File-system implementation of `BackupServicing`. Reads the snapshot tree
/// produced by the hardening scripts under `BACKUP_ROOT` and delegates
/// restoration to the generated `rollback_hardening_<ts>.sh`.
public final class DefaultBackupService: BackupServicing {
    /// Default mirrors macos/config/settings.conf:BACKUP_ROOT.
    public static let defaultBackupRoot = URL(fileURLWithPath: "/var/backups/macos_hardening")

    private let backupRoot: URL
    private let shell: ShellExecuting
    private let logger = AppLogger(category: .backup)

    public init(
        backupRoot: URL = DefaultBackupService.defaultBackupRoot,
        shell: ShellExecuting
    ) {
        self.backupRoot = backupRoot
        self.shell = shell
    }

    // MARK: - BackupServicing

    public func listSnapshots() async throws -> [Snapshot] {
        let fileManager = FileManager.default

        // Read the root directly. A fileExists check cannot tell "no backups
        // yet" apart from "not allowed to read it".
        // macOS ships /var/backups as 700 root:wheel, and the first Apply sets
        // it to 711. A parent the user cannot search means no Apply has run, so
        // no snapshot exists yet. A permission error under a searchable parent
        // means the root itself needs repair.
        let contents: [URL]
        do {
            contents = try fileManager.contentsOfDirectory(
                at: backupRoot,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // Fresh install: no backup root yet.
            logger.info("Backup root missing: \(self.backupRoot.path)")
            return []
        } catch let error as CocoaError where error.code == .fileReadNoPermission {
            let parent = backupRoot.deletingLastPathComponent()
            if access(parent.path, X_OK) != 0 {
                logger.info("Backup root parent not searchable before first Apply: \(parent.path)")
                return []
            }
            logger.error("Backup root not readable: \(self.backupRoot.path)")
            throw BackupError.backupRootInaccessible(backupRoot)
        } catch {
            logger.error("Failed to read backup root: \(error.localizedDescription)")
            throw BackupError.backupRootMissing(backupRoot)
        }

        let snapshots: [Snapshot] = contents.compactMap { url in
            // Foundation can enumerate /var as /private/var. Keep the configured
            // root so a script marker must match the full intended path.
            parseSnapshotDirectory(backupRoot.appendingPathComponent(url.lastPathComponent, isDirectory: true))
        }
        return snapshots.sorted { $0.timestamp > $1.timestamp }
    }

    public func plannedSnapshotPath(at date: Date) -> URL {
        let stamp = Self.timestampFormatter.string(from: date)
        return backupRoot.appendingPathComponent("backup_\(stamp)", isDirectory: true)
    }

    public func restore(_ snapshot: Snapshot) async throws {
        guard snapshot.rollbackScriptPath != nil else {
            throw BackupError.missingRollbackScript(snapshot.id)
        }
        let rollback = try trustedRollback(for: snapshot)
        if rollbackProvablyMissing(rollback, in: rollback.deletingLastPathComponent()) {
            throw BackupError.missingRollbackScript(rollback)
        }

        logger.info("Restoring snapshot \(snapshot.id.path) via \(rollback.path)")

        let invocation = Self.restoreInvocation(rollback: rollback, backupRoot: backupRoot)

        do {
            let result = try await shell.run(invocation)
            guard result.exitCode == 0 else {
                throw BackupError.restoreFailed(
                    message: "rollback exited \(result.exitCode): \(result.stderr)"
                )
            }
            guard RollbackOutcome(stdout: result.stdout) == .success else {
                throw BackupError.restoreFailed(message: "The rollback did not confirm a complete restore.")
            }
        } catch let error as BackupError {
            throw error
        } catch {
            throw BackupError.restoreFailed(message: error.localizedDescription)
        }
    }

    public func restoreStreaming(_ snapshot: Snapshot) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        AsyncThrowingStream { continuation in
            guard snapshot.rollbackScriptPath != nil else {
                continuation.finish(throwing: BackupError.missingRollbackScript(snapshot.id))
                return
            }
            let rollback: URL
            do {
                rollback = try self.trustedRollback(for: snapshot)
            } catch {
                continuation.finish(throwing: error)
                return
            }
            if self.rollbackProvablyMissing(rollback, in: rollback.deletingLastPathComponent()) {
                continuation.finish(throwing: BackupError.missingRollbackScript(rollback))
                return
            }

            self.logger.info("Restoring snapshot \(snapshot.id.path) (stream) via \(rollback.path)")

            let invocation = Self.restoreInvocation(rollback: rollback, backupRoot: self.backupRoot)

            let underlying = self.shell.stream(invocation)
            let task = Task {
                do {
                    for try await chunk in underlying {
                        continuation.yield(chunk)
                    }
                    continuation.finish()
                } catch ShellExecutionError.userCancelledAuthorization {
                    continuation.finish(throwing: ShellExecutionError.userCancelledAuthorization)
                } catch {
                    continuation.finish(throwing: BackupError.restoreFailed(message: error.localizedDescription))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Removes every snapshot whose timestamp is strictly older than `date`.
    /// Returns the paths that were targeted for deletion so the caller can
    /// log or audit the action.
    ///
    /// Safety contract:
    ///   1. Hands argv directly to `/bin/rm -rf --` (never builds a shell
    ///      command string). The `--` sentinel guarantees that even a
    ///      path starting with `-` is treated as a positional argument.
    ///   2. Every targeted path must live under `backupRoot`. The check runs
    ///      on the URL's standardized path. Standardizing collapses `..`, so
    ///      `/var/backups/macos_hardening/../../etc` does not escape. It does
    ///      not resolve symlinks. Anything outside is dropped from the call
    ///      before the rm runs.
    ///   3. Empty path or `/` is rejected outright. A parsing bug that
    ///      produces an empty `Snapshot.id` then cannot hand `/` to root rm.
    ///   4. The call goes through a single elevated invocation so the
    ///      user sees exactly one auth prompt per purge.
    public func deleteSnapshots(olderThan date: Date) async throws -> [URL] {
        let snapshots = try await listSnapshots()
        let stale = snapshots.filter { $0.timestamp < date }
        guard !stale.isEmpty else { return [] }

        let acceptable = Self.acceptablePurgeCandidates(
            snapshots: stale.map(\.id),
            under: backupRoot,
            log: { [logger] path in
                logger.warning("Refusing to purge snapshot outside backup root: \(path)")
            }
        )

        guard !acceptable.isEmpty else { return [] }

        var arguments: [String] = ["-rf", "--"]
        for candidate in acceptable {
            arguments.append(candidate.path)
            // Also remove the sidecar so a purge leaves no orphan .meta. The
            // sidecar sits in the already-validated parent. -f tolerates a
            // missing sidecar.
            arguments.append(candidate.path + ".meta")
        }
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/rm"),
            arguments: arguments,
            elevated: true
        )

        do {
            let result = try await shell.run(invocation)
            guard result.exitCode == 0 else {
                throw BackupError.purgeFailed(message: "rm exited \(result.exitCode): \(result.stderr)")
            }
        } catch let error as BackupError {
            throw error
        } catch {
            throw BackupError.purgeFailed(message: error.localizedDescription)
        }

        return acceptable
    }

    /// Removes every snapshot under the backup root. Same safety contract as
    /// `deleteSnapshots(olderThan:)`. The argv goes straight to
    /// `/bin/rm -rf --`. Every target must standardize strictly under
    /// `backupRoot`. A single elevated invocation means one auth prompt for
    /// the whole purge. Returns the paths that were targeted for deletion.
    public func deleteAllSnapshots() async throws -> [URL] {
        let snapshots = try await listSnapshots()
        guard !snapshots.isEmpty else { return [] }

        let acceptable = Self.acceptablePurgeCandidates(
            snapshots: snapshots.map(\.id),
            under: backupRoot,
            log: { [logger] path in
                logger.warning("Refusing to purge snapshot outside backup root: \(path)")
            }
        )
        guard !acceptable.isEmpty else { return [] }

        var arguments: [String] = ["-rf", "--"]
        for candidate in acceptable {
            arguments.append(candidate.path)
            arguments.append(candidate.path + ".meta")
        }
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/rm"),
            arguments: arguments,
            elevated: true
        )

        do {
            let result = try await shell.run(invocation)
            guard result.exitCode == 0 else {
                throw BackupError.purgeFailed(message: "rm exited \(result.exitCode): \(result.stderr)")
            }
        } catch let error as BackupError {
            throw error
        } catch {
            throw BackupError.purgeFailed(message: error.localizedDescription)
        }

        return acceptable
    }

    public func recordKind(_ kind: SnapshotKind, near plannedPath: URL) async {
        // The planned directory name carries the planned creation time. If the
        // path is not a backup_* directory there is nothing sane to match.
        guard let (datePart, timePart) = Self.parseSnapshotName(plannedPath.lastPathComponent),
              let plannedDate = Self.timestampFormatter.date(from: "\(datePart)_\(timePart)") else {
            logger.warning("recordKind: not a backup_* path, skipping: \(plannedPath.path)")
            return
        }

        // Directory names are unique in this single-root listing. Foundation
        // may normalize the parent path when enumerating directories.
        // Keep the time window for callers that only have a planned path.
        guard let snapshots = try? await listSnapshots(),
              let target = snapshots.first(where: { $0.id.lastPathComponent == plannedPath.lastPathComponent })
                ?? snapshots.first(where: { abs($0.timestamp.timeIntervalSince(plannedDate)) <= 300 })
        else {
            logger.warning("recordKind: no snapshot near \(plannedPath.lastPathComponent), skipping")
            return
        }

        let marker = target.id.appendingPathComponent(Self.kindMarkerName)
        do {
            try kind.rawValue.write(to: marker, atomically: true, encoding: .utf8)
        } catch {
            // Root-owned snapshot dirs are not writable from the GUI process.
            // The kind is display metadata only, so failing silently is fine.
            logger.warning("recordKind: could not write \(marker.path): \(error.localizedDescription)")
        }
    }

    public func deleteSnapshot(_ snapshot: Snapshot) async throws {
        // Same safety contract as the age-based purge: only ever rm a path that
        // standardizes to something strictly under the backup root.
        let acceptable = Self.acceptablePurgeCandidates(
            snapshots: [snapshot.id],
            under: backupRoot,
            log: { [logger] path in
                logger.warning("Refusing to delete snapshot outside backup root: \(path)")
            }
        )
        guard let target = acceptable.first else {
            throw BackupError.purgeFailed(message: "Snapshot is not under the backup root.")
        }

        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/rm"),
            arguments: ["-rf", "--", target.path, target.path + ".meta"],
            elevated: true
        )
        do {
            let result = try await shell.run(invocation)
            guard result.exitCode == 0 else {
                throw BackupError.purgeFailed(message: "rm exited \(result.exitCode): \(result.stderr)")
            }
        } catch let error as BackupError {
            throw error
        } catch {
            throw BackupError.purgeFailed(message: error.localizedDescription)
        }
    }

    // MARK: - Safety filters

    /// Returns the subset of `snapshots` whose standardized path strictly
    /// lives under `root`. Exposed at static scope so it can be exercised
    /// with adversarial inputs the regular listSnapshots pipeline cannot
    /// produce (path traversal, absolute paths outside the root, `/`).
    static func acceptablePurgeCandidates(
        snapshots: [URL],
        under root: URL,
        log: (String) -> Void = { _ in }
    ) -> [URL] {
        let safeRoot = root.standardizedFileURL.path
        return snapshots.compactMap { snapshot in
            let candidate = snapshot.standardizedFileURL.path
            guard candidate.count > 1,
                  candidate != "/",
                  candidate.hasPrefix(safeRoot + "/")
            else {
                log(candidate)
                return nil
            }
            return URL(fileURLWithPath: candidate)
        }
    }

    // MARK: - Restore guard

    /// Rebuilds the rollback path from the backup root and the snapshot's
    /// directory name, so nothing but the `backup_YYYYMMDD_HHMMSS` name is
    /// taken from the snapshot value. Throws when the snapshot does not sit
    /// directly under the backup root.
    func trustedRollback(for snapshot: Snapshot) throws -> URL {
        let name = snapshot.id.lastPathComponent
        let parent = snapshot.id.deletingLastPathComponent()
        let sameParent = parent.standardizedFileURL.path == backupRoot.standardizedFileURL.path
            || parent.resolvingSymlinksInPath().path == backupRoot.resolvingSymlinksInPath().path
        guard sameParent, let (datePart, timePart) = Self.parseSnapshotName(name) else {
            logger.warning("Refusing to restore snapshot outside backup root: \(snapshot.id.path)")
            throw BackupError.restoreFailed(message: "Snapshot is not under the backup root.")
        }
        return backupRoot
            .appendingPathComponent(name, isDirectory: true)
            .appendingPathComponent("rollback_hardening_\(datePart)_\(timePart).sh")
    }

    /// The rollback runs as root. Before executing it, the root shell checks
    /// in its own context that the backup root, the snapshot directory and
    /// the rollback are owned by `owner` (always 0 in production), of the
    /// expected type (a symlink fails), and not writable by group or others.
    /// A same-user process can then neither plant nor swap what root runs.
    ///
    /// No working directory: the snapshot dir is 700 root-owned, and the
    /// non-root GUI cannot chdir into it. That chdir would fail the launch.
    /// The rollback resolves its own directory via BASH_SOURCE.
    static func restoreInvocation(rollback: URL, backupRoot: URL, owner: uid_t = 0) -> ScriptInvocation {
        ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", rollbackGuardScript, "opsek-restore", String(owner), backupRoot.path, rollback.path],
            elevated: true
        )
    }

    /// `sh -c` body for `restoreInvocation`. Arguments: owner uid, backup
    /// root, rollback path. Kept on one line because it travels inside an
    /// AppleScript string literal. `stat -f` uses lstat, so a symlink reports
    /// its own type and fails the check.
    static let rollbackGuardScript = [
        "owner=$1; root=$2; rollback=$3; snapshot=${rollback%/*}",
        "fail() { echo \"Refusing to restore: $1\" >&2; exit 97; }",
        "locked() { info=$(/usr/bin/stat -f '%u 0%p' \"$1\") || return 1; uid=${info% *}; mode=${info#* };"
            + " [ \"$uid\" = \"$owner\" ] && [ $((mode & 0170000)) -eq $(($2)) ] && [ $((mode & 022)) -eq 0 ]; }",
        "[ \"${snapshot%/*}\" = \"$root\" ] || fail \"$rollback is not inside $root\"",
        "locked \"$root\" 0040000 || fail \"$root is not a directory owned by root and closed to other users\"",
        "locked \"$snapshot\" 0040000 || fail \"$snapshot is not a directory owned by root and closed to other users\"",
        "locked \"$rollback\" 0100000 || fail \"$rollback is not a file owned by root and closed to other users\"",
        // A legacy script could delete an existing drop-in when no copy was captured.
        // Allow the one line that Strict writes, so an older point can still undo Strict.
        "timeout=/etc/sudoers.d/timeout",
        "if /usr/bin/grep -Fq 'rm -f /etc/sudoers.d/timeout' \"$rollback\""
            + " && ! /usr/bin/grep -Fq '.sudo_timeout_absent.meta' \"$rollback\""
            + " && [ ! -f \"$snapshot/etc/sudoers.d/timeout\" ] && { [ -e \"$timeout\" ] || [ -L \"$timeout\" ]; }"
            + " && { [ -L \"$timeout\" ] || [ \"$(/bin/cat \"$timeout\")\" != 'Defaults timestamp_timeout=0' ]; };"
            + " then fail 'This older restore point may delete an existing sudo timeout.'; fi",
        "exec /bin/bash \"$rollback\""
    ].joined(separator: "; ")

    // MARK: - Internals

    /// Marker file inside a snapshot directory naming the flow that created
    /// it (`SnapshotKind.rawValue`). Hidden so recursive file counts and the
    /// root listing never pick it up as content.
    static let kindMarkerName = ".opsek_kind"

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter
    }()

    /// Parses `backup_YYYYMMDD_HHMMSS`. Directories that don't match are
    /// silently ignored, since they may be leftovers from manual edits.
    static func parseSnapshotName(_ name: String) -> (date: String, time: String)? {
        guard name.hasPrefix("backup_"), name.count == "backup_YYYYMMDD_HHMMSS".count else {
            return nil
        }
        let suffix = String(name.dropFirst("backup_".count))
        let parts = suffix.split(separator: "_", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        let datePart = String(parts[0])
        let timePart = String(parts[1])
        guard datePart.count == 8, timePart.count == 6,
              datePart.allSatisfy({ $0.isNumber }),
              timePart.allSatisfy({ $0.isNumber }) else {
            return nil
        }
        return (datePart, timePart)
    }

    private func parseSnapshotDirectory(_ url: URL) -> Snapshot? {
        let fileManager = FileManager.default
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            return nil
        }

        guard let (datePart, timePart) = Self.parseSnapshotName(url.lastPathComponent),
              let timestamp = Self.timestampFormatter.date(from: "\(datePart)_\(timePart)") else {
            return nil
        }

        let rollback = url.appendingPathComponent("rollback_hardening_\(datePart)_\(timePart).sh")
        let kind = readSnapshotKind(in: url)

        // Prefer the world-readable <dir>.meta sidecar: the snapshot dir is 700
        // root-owned, so the GUI cannot count files inside it. A present sidecar
        // means the run finished, so the rollback exists.
        if let meta = readSnapshotMetadata(for: url) {
            // Use the convention-derived path, not the sidecar's rollbackName:
            // the rollback runs as root, so its path must come from the trusted
            // directory name, not external file content.
            return Snapshot(
                id: url,
                timestamp: timestamp,
                fileCount: meta.fileCount,
                totalSizeBytes: meta.sizeBytes,
                rollbackScriptPath: rollback,
                kind: kind
            )
        }

        // No sidecar (pre-sidecar snapshot or dry-run): enumerate directly.
        let (fileCount, sizeBytes) = enumerateRecursively(url)

        // An elevated run (CLI sudo or the app's privileged apply) creates the
        // snapshot, so root owns the snapshot directory with mode 700. The GUI
        // runs as the normal user and cannot descend into it. `fileExists` on
        // the rollback script then returns false even though the script is
        // there. The rollback script name is fixed by convention, and the
        // elevated restore can read it. So trust the convention: point at the
        // expected path and let the elevated restore verify it. A readability
        // check from the GUI cannot see inside the directory.
        let rollbackReadable = fileManager.isReadableFile(atPath: rollback.path)
        let rollbackExists = rollbackReadable || !fileManager.isReadableFile(atPath: url.path)

        return Snapshot(
            id: url,
            timestamp: timestamp,
            fileCount: fileCount,
            totalSizeBytes: sizeBytes,
            rollbackScriptPath: rollbackExists ? rollback : nil,
            kind: kind
        )
    }

    /// Reads the optional `.opsek_kind` marker inside a snapshot directory.
    /// Absent, unreadable (700 root-owned dirs), or unknown content maps to
    /// nil. A snapshot without a readable marker lists with no kind.
    private func readSnapshotKind(in snapshotDir: URL) -> SnapshotKind? {
        let marker = snapshotDir.appendingPathComponent(Self.kindMarkerName)
        guard let raw = try? String(contentsOf: marker, encoding: .utf8) else {
            return nil
        }
        return SnapshotKind(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Parsed contents of a `<snapshot>.meta` sidecar written by the hardening
    /// run, format `fileCount|sizeBytes|rollbackScriptName`.
    private struct SnapshotMetadata {
        let fileCount: Int
        let sizeBytes: Int64
        let rollbackName: String
    }

    private func readSnapshotMetadata(for snapshotDir: URL) -> SnapshotMetadata? {
        let metaURL = URL(fileURLWithPath: snapshotDir.path + ".meta")
        guard let raw = try? String(contentsOf: metaURL, encoding: .utf8) else {
            return nil
        }
        let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let fields = line.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
        guard fields.count == 3,
              let fileCount = Int(fields[0].trimmingCharacters(in: .whitespaces)),
              let sizeBytes = Int64(fields[1].trimmingCharacters(in: .whitespaces)) else {
            return nil
        }
        let rollbackName = fields[2].trimmingCharacters(in: .whitespaces)
        guard !rollbackName.isEmpty else { return nil }
        return SnapshotMetadata(fileCount: fileCount, sizeBytes: sizeBytes, rollbackName: rollbackName)
    }

    /// True only when the rollback is provably absent. The snapshot dir is
    /// usually 700 root-owned, so the GUI cannot stat the script even when it
    /// exists. Trust fileExists only when the dir is readable here. Otherwise
    /// the elevated rollback is the authority.
    private func rollbackProvablyMissing(_ rollback: URL, in snapshotDir: URL) -> Bool {
        let fileManager = FileManager.default
        return fileManager.isReadableFile(atPath: snapshotDir.path)
            && !fileManager.fileExists(atPath: rollback.path)
    }

    private func enumerateRecursively(_ url: URL) -> (fileCount: Int, sizeBytes: Int64) {
        let fileManager = FileManager.default
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            return (0, 0)
        }

        var count = 0
        var size: Int64 = 0
        for case let fileURL as URL in enumerator {
            let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values?.isRegularFile == true else { continue }
            count += 1
            size += Int64(values?.fileSize ?? 0)
        }
        return (count, size)
    }
}
