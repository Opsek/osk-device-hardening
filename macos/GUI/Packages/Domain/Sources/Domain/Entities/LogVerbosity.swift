import Foundation

/// Granularity of in-app log surfacing. Maps to filter levels applied to
/// the AppLogger sink that backs the live log view.
public enum LogVerbosity: String, Sendable, Codable, CaseIterable {
    case errorsOnly
    case standard
    case verbose
}
