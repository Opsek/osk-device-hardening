import SwiftUI
import XCTest
import SharedFeatureUI

@MainActor
final class ApplyConfirmationTests: XCTestCase {
    func testPlanningBackupOpensReviewImmediatelyAndOnlyConfirmsOnNextClick() async throws {
        var calls: [Bool] = []
        let sheet = ApplyConfirmationSheet(
            context: .init(applyTitle: "Review", appliesSummary: "Example",
                           plannedSnapshotPath: URL(fileURLWithPath: "example")),
            onConfirm: { behavior, remember, preview in
                XCTAssertEqual(behavior, .createSnapshot)
                XCTAssertFalse(remember)
                calls.append(preview)
            },
            onCancel: { XCTFail("Unexpected cancellation") }
        )
        let host = NSHostingView(rootView: sheet)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                              styleMask: .borderless, backing: .buffered, defer: true)
        window.contentView = host
        window.alphaValue = 0
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        func clickPrimary(count: Int = 1) async throws {
            host.layoutSubtreeIfNeeded()
            let point = host.convert(NSPoint(x: host.bounds.maxX - 50, y: host.isFlipped ? host.bounds.maxY - 43 : 43), to: nil)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = try XCTUnwrap(NSEvent.mouseEvent(
                    with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 1, clickCount: count, pressure: 1
                ))
                window.sendEvent(event)
                try await Task.sleep(nanoseconds: 50_000_000)
            }
        }
        try await Task.sleep(nanoseconds: 100_000_000)
        let initialHeight = host.fittingSize.height
        try await clickPrimary()
        XCTAssertTrue(calls.isEmpty)
        let reviewHeight = host.fittingSize.height
        XCTAssertNotEqual(reviewHeight, initialHeight, "Review must open immediately")
        try await clickPrimary(count: 2)
        XCTAssertTrue(calls.isEmpty, "A double click must not apply changes")
        try await Task.sleep(for: .seconds(NSEvent.doubleClickInterval))
        try await clickPrimary()
        XCTAssertEqual(calls, [false])
    }
}
