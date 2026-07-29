import Foundation

/// Supplies static device facts for display. Implemented in Data with
/// sysctl / ProcessInfo; kept behind a protocol so view models stay testable.
public protocol DeviceInfoProviding: Sendable {
    func deviceInfo() -> DeviceInfo
}
