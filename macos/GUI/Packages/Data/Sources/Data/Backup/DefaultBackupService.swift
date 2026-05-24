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

        guard fileManager.fileExists(atPath: backupRoot.path) else {
            // Empty list rather than error: a fresh install has no backups yet
            // and we don't want to crash the snapshots view.
            logger.info("Backup root missing: \(self.backupRoot.path)")
            return []
        }

        let contents: [URL]
        do {
            contents = try fileManager.contentsOfDirectory(
                at: backupRoot,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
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
        guard FileManager.default.fileExists(atPath: rollback.path) else {
            throw BackupError.missingRollbackScript(rollback)
        }

        logger.info("Restoring snapshot \(snapshot.id.path) via \(rollback.path)")

        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/bash"),
            arguments: [rollback.path],
            workingDirectory: snapshot.id,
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
            guard FileManager.default.fileExists(atPath: rollback.path) else {
                continuation.finish(throwing: BackupError.missingRollbackScript(rollback))
                return
            }

            self.logger.info("Restoring snapshot \(snapshot.id.path) (stream) via \(rollback.path)")

            let invocation = ScriptInvocation(
                executable: URL(fileURLWithPath: "/bin/bash"),
                arguments: [rollback.path],
                workingDirectory: snapshot.id,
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

    public func deleteSnapshots(olderThan date: Date) async throws -> [URL] {
        let snapshots = try await listSnapshots()
        let stale = snapshots.filter { $0.timestamp < date }
        guard !stale.isEmpty else { return [] }

        // Snapshot directories are owned by root. Build a single shell
        // command that removes them all and run it elevated once, so the
        // user only sees one auth prompt per cleanup.
        let quoted = stale.map { snapshot in
            "'" + snapshot.id.path.replacingOccurrences(of: "'", with: "'\\''") + "'"
        }.joined(separator: " ")
        let invocation = ScriptInvocation(
            executable: URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", "rm -rf -- \(quoted)"],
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

        return stale.map(\.id)
    }

    // MARK: - Internals

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter
    }()

    /// Parses `backup_YYYYMMDD_HHMMSS`. Directories that don't match are
    /// silently ignored — they may be leftovers from manual edits.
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

        let (fileCount, sizeBytes) = enumerateRecursively(url)
        let rollback = url.appendingPathComponent("rollback_hardening_\(datePart)_\(timePart).sh")
        let rollbackExists = fileManager.fileExists(atPath: rollback.path)

        return Snapshot(
            id: url,
            timestamp: timestamp,
            fileCount: fileCount,
            totalSizeBytes: sizeBytes,
            rollbackScriptPath: rollbackExists ? rollback : nil
        )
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
