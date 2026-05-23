import Foundation

/// Marker protocol for errors that surface to the user.
/// Conforming types must provide a localized message that is safe to display.
public protocol UserFacingError: Error, Sendable {
    var userMessage: String { get }
}
