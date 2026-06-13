import SwiftUI
import AppKit

/// Posts a VoiceOver announcement. Uses the AppKit notification API directly
/// because SwiftUI's `AccessibilityNotification.Announcement` is macOS 14+ and
/// the app targets macOS 13.
public func postAccessibilityAnnouncement(_ message: String) {
    let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { return }
    NSAccessibility.post(
        element: NSApp as Any,
        notification: .announcementRequested,
        userInfo: [
            .announcement: text,
            .priority: NSAccessibilityPriorityLevel.high.rawValue
        ]
    )
}

public extension View {
    /// Announces `error` to VoiceOver each time it becomes non-nil, so a blind
    /// user hears a failure that otherwise only appears as silent inline text.
    func announcesError(_ error: String?) -> some View {
        onChange(of: error) { newValue in
            if let newValue, !newValue.isEmpty {
                postAccessibilityAnnouncement("Error: \(newValue)")
            }
        }
    }
}
