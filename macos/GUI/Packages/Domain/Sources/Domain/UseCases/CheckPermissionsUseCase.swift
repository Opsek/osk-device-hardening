import Foundation

/// Resolves the status of every requirement the app currently cares about.
/// Returned map is used by the root view to render permission banners and
/// by LockedFeatureButton consumers.
public struct CheckPermissionsUseCase: Sendable {
    private let permissionService: PermissionChecking

    public init(permissionService: PermissionChecking) {
        self.permissionService = permissionService
    }

    public func callAsFunction(
        requirements: [PermissionRequirement] = PermissionRequirement.allCases
    ) async -> [PermissionRequirement: PermissionStatus] {
        await permissionService.statuses(of: requirements)
    }
}
