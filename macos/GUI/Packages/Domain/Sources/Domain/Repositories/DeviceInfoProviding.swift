import Foundation

/// Supplies static device facts for display. Implemented in Data with
/// sysctl and ProcessInfo. The protocol keeps view models testable.
public protocol DeviceInfoProviding: Sendable {
    func deviceInfo() -> DeviceInfo
}
