import Foundation

/// Queries the current status of one or more permission requirements.
/// Implementations should be cheap and non-blocking, because the GUI
/// re-queries on app foreground and on user-triggered "Refresh" actions.
public protocol PermissionChecking: Sendable {
    func status(of requirement: PermissionRequirement) async -> PermissionStatus

    func statuses(
        of requirements: [PermissionRequirement]
    ) async -> [PermissionRequirement: PermissionStatus]
}
