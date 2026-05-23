import Foundation
import os

/// Categories used across the app. Each maps to an `os.Logger` instance
/// scoped under the shared OPSEK subsystem.
public enum LogCategory: String, Sendable {
    case shell
    case backup
    case permissions
    case settings
    case ui
    case general
}

/// Thin wrapper over `os.Logger` so call sites do not have to repeat the
/// subsystem string and so we can swap the backend later (e.g. file sink,
/// in-memory ring buffer for the live log view) without touching call sites.
public struct AppLogger: Sendable {
    public static let subsystem = "io.opsek.ossecurity"

    private let logger: os.Logger

    public init(category: LogCategory) {
        self.logger = os.Logger(subsystem: Self.subsystem, category: category.rawValue)
    }

    public func debug(_ message: String) { logger.debug("\(message, privacy: .public)") }
    public func info(_ message: String) { logger.info("\(message, privacy: .public)") }
    public func notice(_ message: String) { logger.notice("\(message, privacy: .public)") }
    public func warning(_ message: String) { logger.warning("\(message, privacy: .public)") }
    public func error(_ message: String) { logger.error("\(message, privacy: .public)") }
    public func fault(_ message: String) { logger.fault("\(message, privacy: .public)") }
}
