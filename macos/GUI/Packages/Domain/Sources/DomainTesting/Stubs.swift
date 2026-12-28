import Foundation
import Domain

/// Stub `SecurityAuditing` that returns a canned summary or throws a
/// preset error. Tests mutate `stubbedSummary` / `stubbedError` between
/// invocations to drive view-model branches.
public final class StubAuditor: SecurityAuditing, @unchecked Sendable {
    public var stubbedSummary: SecurityAuditSummary = SecurityAuditSummary(results: [])
    public var stubbedError: Error?
    public private(set) var callCount = 0

    public init() {}

    public func runAudit() async throws -> SecurityAuditSummary {
        callCount += 1
        if let stubbedError { throw stubbedError }
        return stubbedSummary
    }

    public func parseSummary(from rawOutput: String) -> SecurityAuditSummary {
        stubbedSummary
    }
}

/// Stub `PermissionChecking` returning per-requirement statuses from a
/// dictionary. Anything not in the dictionary defaults to `.granted` so
/// tests only have to declare the requirements that should be denied.
public final class StubPermissionService: PermissionChecking, @unchecked Sendable {
    public var stubbedStatuses: [PermissionRequirement: PermissionStatus] = [:]

    public init() {}

    public func status(of requirement: PermissionRequirement) async -> PermissionStatus {
        stubbedStatuses[requirement] ?? .granted
    }

    public func statuses(of requirements: [PermissionRequirement]) async -> [PermissionRequirement: PermissionStatus] {
        var map: [PermissionRequirement: PermissionStatus] = [:]
        for r in requirements {
            map[r] = stubbedStatuses[r] ?? .granted
        }
        return map
    }
}

/// Stub `HardeningApplying` that replays canned chunks to the streaming
/// caller. `receivedRequest` captures the last invocation so tests can
/// assert that the right profile / options were forwarded.
public final class StubHardener: HardeningApplying, @unchecked Sendable {
    public var receivedRequest: HardeningRequest?
    public var receivedCustomRequest: CustomHardeningRequest?
    public var stubbedChunks: [ScriptOutputChunk] = []
    public var stubbedError: Error?

    public init() {}

    public func apply(_ request: HardeningRequest) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        receivedRequest = request
        return makeStream()
    }

    public func applyCustom(_ request: CustomHardeningRequest) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        receivedCustomRequest = request
        return makeStream()
    }

    public var createSnapshotCalled = false
    public var stubbedCreateSnapshotError: Error?
    public var stubbedSnapshotOutput = ""
    public func createSnapshot() async throws -> String {
        createSnapshotCalled = true
        if let stubbedCreateSnapshotError { throw stubbedCreateSnapshotError }
        return stubbedSnapshotOutput
    }

    private func makeStream() -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        let chunks = stubbedChunks
        let error = stubbedError
        return AsyncThrowingStream { continuation in
            for chunk in chunks {
                continuation.yield(chunk)
            }
            if let error {
                continuation.finish(throwing: error)
            } else {
                continuation.finish()
            }
        }
    }
}

/// Stub `BackupServicing` exposing tweak points for every method tests
/// care about. Defaults match the empty-system baseline: no snapshots,
/// a fixed planned path, and no-op restore / delete.
public final class StubBackupService: BackupServicing, @unchecked Sendable {
    public var stubbedSnapshots: [Snapshot] = []
    public var stubbedListError: Error?
    public var stubbedPlannedPath: URL = URL(fileURLWithPath: "/tmp/ossec-tests/backup_99999999_999999")
    public var stubbedRestoreError: Error?
    public var stubbedRestoreChunks: [ScriptOutputChunk] = []
    public var stubbedDeletedURLs: [URL] = []
    public var stubbedDeleteError: Error?
    public private(set) var lastRestoredSnapshotID: URL?
    public private(set) var lastPurgeCutoff: Date?

    public init() {}

    public func listSnapshots() async throws -> [Snapshot] {
        if let stubbedListError { throw stubbedListError }
        return stubbedSnapshots
    }

    public func plannedSnapshotPath(at date: Date) -> URL { stubbedPlannedPath }

    public func restore(_ snapshot: Snapshot) async throws {
        lastRestoredSnapshotID = snapshot.id
        if let stubbedRestoreError { throw stubbedRestoreError }
    }

    public func restoreStreaming(_ snapshot: Snapshot) -> AsyncThrowingStream<ScriptOutputChunk, Error> {
        lastRestoredSnapshotID = snapshot.id
        let chunks = stubbedRestoreChunks
        let error = stubbedRestoreError
        return AsyncThrowingStream { continuation in
            for chunk in chunks {
                continuation.yield(chunk)
            }
            if let error {
                continuation.finish(throwing: error)
            } else {
                continuation.finish()
            }
        }
    }

    public func deleteSnapshots(olderThan date: Date) async throws -> [URL] {
        lastPurgeCutoff = date
        if let stubbedDeleteError { throw stubbedDeleteError }
        return stubbedDeletedURLs
    }

    public private(set) var didDeleteAll: Bool = false
    public func deleteAllSnapshots() async throws -> [URL] {
        didDeleteAll = true
        if let stubbedDeleteError { throw stubbedDeleteError }
        return stubbedDeletedURLs
    }

    public private(set) var lastDeletedSnapshotID: URL?
    public func deleteSnapshot(_ snapshot: Snapshot) async throws {
        lastDeletedSnapshotID = snapshot.id
        if let stubbedDeleteError { throw stubbedDeleteError }
    }
}

/// Stub `MDMGenerating` that returns a canned result or throws a preset
/// error. Captures the last profile (or custom prefix set) asked for so
/// tests can assert the picker selection reaches the service.
public final class StubMDMGenerator: MDMGenerating, @unchecked Sendable {
    public var stubbedResult: MDMGenerationResult?
    public var stubbedError: Error?
    public private(set) var lastRequestedProfile: MDMProfile?
    public private(set) var lastRequestedCustomPrefixes: Set<String>?
    public private(set) var lastRecommendedPrefixes: Set<String>?
    public var onGenerate: (@MainActor @Sendable () -> Void)?

    public init() {}

    public func generate(profile: MDMProfile) async throws -> MDMGenerationResult {
        lastRequestedProfile = profile
        await onGenerate?()
        if let stubbedError { throw stubbedError }
        if let stubbedResult { return stubbedResult }
        return MDMGenerationResult(
            profile: profile,
            mobileconfigURL: URL(fileURLWithPath: "/tmp/ossec-tests/\(profile.rawValue).mobileconfig"),
            generatedAt: Date(timeIntervalSince1970: 0)
        )
    }

    public func generateCustom(
        payloadIdentifierPrefixes: Set<String>,
        recommendedPrefixes: Set<String>
    ) async throws -> MDMGenerationResult {
        lastRequestedCustomPrefixes = payloadIdentifierPrefixes
        lastRecommendedPrefixes = recommendedPrefixes
        await onGenerate?()
        if let stubbedError { throw stubbedError }
        if let stubbedResult { return stubbedResult }
        return MDMGenerationResult(
            profile: .custom,
            mobileconfigURL: URL(fileURLWithPath: "/tmp/ossec-tests/custom.mobileconfig"),
            generatedAt: Date(timeIntervalSince1970: 0)
        )
    }
}
