import Foundation

/// Static facts about the Mac the app is running on, shown as the dashboard
/// header chips. Informational only. The app never uses it for decisions.
public struct DeviceInfo: Sendable, Equatable {
    /// Marketing hardware name, for example "MacBook Pro". Falls back to the
    /// raw model identifier ("Mac14,10") when no friendly name is known.
    public let modelName: String
    /// Chip marketing name, for example "Apple M2 Pro". Nil when unavailable.
    public let chipName: String?
    /// User-facing OS string, for example "macOS 15.5".
    public let osVersion: String

    public init(modelName: String, chipName: String?, osVersion: String) {
        self.modelName = modelName
        self.chipName = chipName
        self.osVersion = osVersion
    }
}
