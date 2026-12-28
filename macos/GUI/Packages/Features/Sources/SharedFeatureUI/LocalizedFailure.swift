import Domain
import Foundation
import Localization

/// Localize app errors at the UI boundary. Keep command diagnostics separate
/// from the explanation and never display raw responses from the update feed.
public enum LocalizedFailure {
    public static func message(for error: Error) -> String {
        func text(_ resource: LocalizedStringResource, _ arguments: CVarArg...) -> String {
            String(format: String(localized: resource), arguments: arguments)
        }
        func missingScript() -> String {
            text(L.Permissions.scriptTreeMissing) + ". " + text(L.Permissions.scriptStep)
        }

        switch error {
        case let update as UpdateCheckError:
            switch update {
            case .network: return text(L.Failure.updateNetwork)
            case .decoding: return text(L.Failure.updateDecoding)
            case .noPublishedRelease: return text(L.Failure.noRelease)
            }
        case let shell as ShellExecutionError:
            switch shell {
            case .launchFailed: return text(L.Failure.launch)
            case .nonZeroExit(let status): return text(L.Failure.exit, Int64(status))
            case .scriptNotFound(let url): return text(L.Failure.scriptMissing, url.path)
            case .userCancelledAuthorization: return text(L.Failure.cancelled)
            }
        case let apply as HardeningError:
            switch apply {
            case .scriptUnavailable: return missingScript()
            case .applyFailed(let code): return text(L.Failure.exit, Int64(code))
            }
        case let audit as SecurityAuditError:
            switch audit {
            case .scriptUnavailable: return missingScript()
            case .cancelled: return text(L.Failure.cancelled)
            case .scriptFailed(let code, let stderr):
                if stderr.lowercased().contains("operation not permitted") {
                    return text(L.Failure.blocked)
                }
                return text(L.Failure.audit, Int64(code))
            }
        case let profile as MDMGenerationError:
            switch profile {
            case .scriptUnavailable: return missingScript()
            case .generationFailed: return text(L.Failure.profile)
            case .outputMissing(let folder): return text(L.Failure.profileMissing, folder.path)
            }
        case let backup as BackupError:
            switch backup {
            case .backupRootMissing(let url): return text(L.Failure.folderMissing, url.path)
            case .backupRootInaccessible(let url): return text(L.Failure.folderAccess, url.path)
            case .invalidSnapshotName(let name): return text(L.Failure.name, name)
            case .missingRollbackScript(let url): return text(L.Failure.restoreScript, url.path)
            case .restoreFailed: return text(L.Failure.restore)
            case .purgeFailed: return text(L.Failure.purge)
            }
        default:
            return error.localizedDescription
        }
    }
}
