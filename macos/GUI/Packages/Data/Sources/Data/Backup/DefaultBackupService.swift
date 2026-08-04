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

        // Read the root directly so we can tell "no backups yet" (no such file)
        // apart from "not allowed to read it" (/var/backups is 700 root:wheel).
        // A plain fileExists check cannot distinguish those two cases.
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
            logger.error("Backup root not readable: \(self.backupRoot.path)")
            throw BackupError.backupRootInaccessible(backupRoot)
        } catch {
            logger.error("Failed to read backup root: \(error.localizedDescription)")
            throw BackupError.backupRootMissing(backupRoot)
        }

        let snapshots: [Snapshot] = contents.compactMap { url in
            parseSnapshotDirectory(url)
        }
        return snapshots.sorted { $0.timestamp > $1.timestamp }
    }

    public func plannedSnapshotPath(at date: Date) -> URL {
        let stamp = Self.timestampFormatter.string(from: date)
        return backupRoot.appendingPathComponent("backup_\(stamp)", isDirectory: true)
    }

    public func restore(_ snapshot: Snapshot) async throws {
        guard let rollback = snapshot.rollbackScriptPath else {
            throw BackupError.missingRollbackScript(snapshot.id)
        }
        if rollbackProvablyMissing(rollback, in: snapshot.id) {
            throw BackupError.missingRollbackScript(rollback)
        }

        logger.info("Restoring snapshot \(snapshot.id.path) via \(rollback.path)")

        // Do NOT set the working directory to the snapshot dir: it is 700
        // root-owned, so the non-root GUI process cannot chdir into it and the
        // launch fails with ShellExecutionError.launchFailed. The rollback script
        // resolves its own directory via BASH_SOURCE, so the cwd does not matter.
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/bash"),
            arguments: [rollback.path],
            elevated: true
        )

        do {
            let result = try await shell.run(invocation)
            guard result.exitCode == 0 else {
                throw BackupError.restoreFailed(
                    message: "rollback exited \(result.exitCode): \(result.stderr)"
                )
            }
        } catch let error as BackupError {
            throw error
        } catch {
            throw BackupError.restoreFailed(message: error.localizedDescription)
        }
    }

    public func restoreStreaming(_ snapshot: Snapshot) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        AsyncThrowingStream { continuation in
            guard let rollback = snapshot.rollbackScriptPath else {
                continuation.finish(throwing: BackupError.missingRollbackScript(snapshot.id))
                return
            }
            if self.rollbackProvablyMissing(rollback, in: snapshot.id) {
                continuation.finish(throwing: BackupError.missingRollbackScript(rollback))
                return
            }

            self.logger.info("Restoring snapshot \(snapshot.id.path) (stream) via \(rollback.path)")

            // No working directory: the snapshot dir is 700 root-owned and the
            // non-root GUI cannot chdir into it, which would fail the launch.
            // The rollback finds its own dir via BASH_SOURCE.
            let invocation = ScriptInvocation(
                executable: URL(fileURLWithPath: "/bin/bash"),
                arguments: [rollback.path],
                elevated: true
            )

            let underlying = self.shell.stream(invocation)
            let task = Task {
                do {
                    for try await chunk in underlying {
                        continuation.yield(chunk)
                    }
                    continuation.finish()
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
    ///   2. Every targeted path must live under `backupRoot`. The check is
    ///      performed against the URL's standardized path, so symlink
    ///      tricks like `/var/backups/macos_hardening/../../etc` do not
    ///      escape. Anything outside is dropped from the call before
    ///      issuing the rm.
    ///   3. Empty path or `/` is rejected outright. This prevents the
    ///      pathological case where a parsing bug produces an empty
    ///      `Snapshot.id` and we end up handing `/` to root rm.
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
            // Also remove the sidecar so a purge leaves no orphan .meta. It is
            // under the already-validated parent; -f tolerates it being absent.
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
    /// `deleteSnapshots(olderThan:)`: argv handed straight to `/bin/rm -rf --`,
    /// every target validated to standardize strictly under `backupRoot`, and a
    /// single elevated invocation so the user sees one auth prompt for the whole
    /// purge. Returns the paths that were targeted for deletion.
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

        // The script stamps the real directory with its own clock, so match
        // the newest snapshot within 5 minutes of the planned one (the
        // listing is newest-first). No-op when nothing plausible exists.
        guard let snapshots = try? await listSnapshots(),
              let target = snapshots.first(where: { abs($0.timestamp.timeIntervalSince(plannedDate)) <= 300 })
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

        // Snapshots are created by an elevated run (CLI sudo or the app's
        // privileged apply), so the snapshot directory is owned by root with
        // mode 700. The GUI runs as the normal user and cannot descend into
        // it, which means `fileExists` on the rollback script returns false
        // even though the script is there. The rollback script name is fixed by
        // convention and restore runs elevated (which can read it), so trust the
        // convention: point at the expected path and let the elevated restore
        // verify it, rather than gating on a readability check that can't see in.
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
    /// Absent, unreadable (700 root-owned dirs) or unknown content maps to
    /// nil so old snapshots keep listing exactly as before.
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
    /// exists; only trust fileExists when the dir is actually readable here,
    /// otherwise let the elevated rollback be the authority.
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
