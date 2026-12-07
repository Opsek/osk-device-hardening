import Foundation

/// Errors thrown by `AppSettings.decodeWithMigration` when the persisted blob
/// parses far enough to read its schema version but is incompatible with the
/// current code, for example because a newer install wrote it.
public enum SettingsMigrationError: Error, Equatable, Sendable {
    /// The persisted payload declares a schema version this binary does not
    /// know how to migrate from. Carries the rejected version so the caller
    /// can log it and fall back to defaults intentionally.
    case unsupportedSchemaVersion(Int)
}

public extension AppSettings {
    /// Reads a previously persisted `AppSettings` blob, applying schema
    /// migrations as needed before handing back the decoded value.
    ///
    /// The wire format is the JSON the type encodes to. Migrations operate on
    /// the JSON dictionary, not on a separate envelope, so a payload without
    /// the version marker still decodes. The `schemaVersion` field on the
    /// struct is the version marker.
    ///
    /// Decision matrix:
    ///   - missing `schemaVersion` → treat as v0 (pre-migration) and migrate forward
    ///   - `schemaVersion == currentSchemaVersion` → straight decode
    ///   - `schemaVersion < currentSchemaVersion` → run each migration in order
    ///   - `schemaVersion > currentSchemaVersion` → throw `.unsupportedSchemaVersion`
    static func decodeWithMigration(
        from data: Data,
        decoder: JSONDecoder = JSONDecoder()
    ) throws -> AppSettings {
        // Decode only the schema version first, so an old blob without the
        // field does not fail here.
        let probe = try decoder.decode(VersionProbe.self, from: data)
        let storedVersion = probe.schemaVersion ?? 0

        if storedVersion > AppSettings.currentSchemaVersion {
            throw SettingsMigrationError.unsupportedSchemaVersion(storedVersion)
        }

        // schemaVersion 0 (missing) and 1 share the same on-disk layout. The
        // field is optional in the persisted JSON. New migrations go in
        // `migrationStep(from:)`.
        var migrated = data
        var version = storedVersion
        while version < AppSettings.currentSchemaVersion {
            migrated = try Self.migrationStep(from: version)(migrated)
            version += 1
        }

        var settings = try decoder.decode(AppSettings.self, from: migrated)
        settings.schemaVersion = AppSettings.currentSchemaVersion
        return settings
    }

    /// Returns the migration function for the step `from → from+1`.
    private static func migrationStep(from: Int) -> (Data) throws -> Data {
        switch from {
        case 0:
            // v0 → v1: v1 adds the schemaVersion field and keeps the payload
            // shape. Inject the field so the final decode sees a valid v1 blob.
            return { data in
                guard
                    var object = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any]
                else { return data }
                if object["schemaVersion"] == nil {
                    object["schemaVersion"] = 1
                }
                return try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
            }
        default:
            // Unreachable while `currentSchemaVersion` is 1. Each new
            // migration gets its own case.
            return { $0 }
        }
    }

    private struct VersionProbe: Codable {
        let schemaVersion: Int?
    }
}
