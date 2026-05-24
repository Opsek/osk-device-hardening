import Foundation

/// Errors thrown by `AppSettings.decodeWithMigration` when the persisted blob
/// can be parsed enough to identify its schema version but is otherwise
/// incompatible with the current code (eg. comes from a newer install).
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
    /// The wire format is the same JSON the type would naturally encode to —
    /// migrations operate on the JSON dictionary, not on a parallel envelope,
    /// so a payload written before this function existed still decodes
    /// correctly. The `schemaVersion` field on the struct doubles as the
    /// version marker.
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
        // Pull out the schema version first without committing to a full
        // decode, so a missing field on the old format doesn't blow up here.
        let probe = try decoder.decode(VersionProbe.self, from: data)
        let storedVersion = probe.schemaVersion ?? 0

        if storedVersion > AppSettings.currentSchemaVersion {
            throw SettingsMigrationError.unsupportedSchemaVersion(storedVersion)
        }

        // No JSON-level migrations needed yet — schemaVersion 0 (missing) and
        // 1 share the same on-disk layout, the field was always optional in
        // the persisted JSON. New migrations get inserted here as
        // `data = try migrateVN_to_VNplus1(data)`.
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

    /// Returns the migration function for the step `from → from+1`. The
    /// switch keeps the migration code mechanical and easy to grep for when
    /// schemaVersion increases.
    private static func migrationStep(from: Int) -> (Data) throws -> Data {
        switch from {
        case 0:
            // v0 → v1: schemaVersion field was added; payload shape unchanged.
            // Patch the JSON object to inject the field so the final decode
            // sees a valid v1 blob.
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
            // Unreachable today; future migrations land here.
            return { $0 }
        }
    }

    private struct VersionProbe: Codable {
        let schemaVersion: Int?
    }
}
