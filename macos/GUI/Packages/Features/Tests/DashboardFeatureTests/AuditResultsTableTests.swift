import DesignSystem
import Domain
import SwiftUI
import XCTest
@testable import DashboardFeature

@MainActor
final class AuditResultsTableTests: XCTestCase {
    private func rowSize(_ result: SecurityCheckResult, width: CGFloat, scale: CGFloat,
                         expanded: Bool = false, live: Bool = false) -> CGSize {
        let row = CheckRow(result: result, useSeverity: !live, isExpanded: expanded, onToggle: {})
            .environment(\.opsekUIScale, scale)
            .frame(width: width)
        return NSHostingView(rootView: row).fittingSize
    }

    func testExpandedExplanationHasSpaceAboveAndBelowAtBothZoomLevels() {
        let firewall = SecurityCheckResult(level: .success, message: "CIS 2.7.1 - Firewall is enabled")
        for (width, scale): (CGFloat, CGFloat) in [(740, 1), (2178, 1.6)] {
            let closed = rowSize(firewall, width: width, scale: scale)
            let open = rowSize(firewall, width: width, scale: scale, expanded: true)
            let explanation = NSHostingView(rootView: Text(CheckDetails(firewall).explanation)
                .opsekFont(.caption)
                .environment(\.opsekUIScale, scale)
                .frame(width: width - 48 * scale)).fittingSize
            XCTAssertGreaterThanOrEqual(open.height - closed.height - explanation.height, 18 * scale)
        }
    }

    func testLongStatusWrapsOnCompletionButLiveFeedKeepsFixedRowHeight() {
        let status = SecurityCheckResult(level: .info, message: "CIS 1.1 - Update status unknown")
        for (width, scale): (CGFloat, CGFloat) in [(740, 1), (2178, 1.6)] {
            let live = rowSize(status, width: width, scale: scale, live: true)
            XCTAssertEqual(live.height, 36 * scale, accuracy: 1)
            let done = rowSize(status, width: width, scale: scale)
            if scale == 1 {
                XCTAssertGreaterThan(done.height, live.height)
            } else {
                XCTAssertEqual(done.height, live.height, accuracy: 1)
            }
        }
    }

    func testOpeningLastVisibleRowRevealsExplanationAboveFooter() throws {
        let rows = (0..<7).map { _ in
            SecurityCheckResult(level: .success, message: "CIS 2.7.1 - Firewall is enabled", category: .network)
        }
        func list(_ id: UUID?) -> some View {
            CompletedChecks(rows: rows, expandedRowID: .constant(id), onWidthChange: { _ in })
                .frame(width: 754, height: 152)
        }
        func findScrollView(in view: NSView) -> NSScrollView? {
            if let scroll = view as? NSScrollView { return scroll }
            for child in view.subviews {
                if let scroll = findScrollView(in: child) { return scroll }
            }
            return nil
        }

        let host = NSHostingView(rootView: list(nil))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 754, height: 152),
                              styleMask: .borderless, backing: .buffered, defer: true)
        window.contentView = host
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()
        let scroll = try XCTUnwrap(findScrollView(in: host))
        let document = try XCTUnwrap(scroll.documentView)
        let closedHeight = document.bounds.height
        XCTAssertEqual(scroll.documentVisibleRect.minY, 0, accuracy: 1)
        host.rootView = list(rows[3].id)
        host.layoutSubtreeIfNeeded()
        let deadline = Date().addingTimeInterval(1)
        while scroll.documentVisibleRect.minY == 0 && Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        let extra = document.bounds.height - closedHeight
        XCTAssertGreaterThan(extra, 0)
        let rowHeight = closedHeight / CGFloat(rows.count)
        XCTAssertLessThanOrEqual(scroll.documentVisibleRect.minY, 3 * rowHeight)
        XCTAssertGreaterThanOrEqual(scroll.documentVisibleRect.maxY + 1, 4 * rowHeight + extra)
    }

    func testDashboardStatusKeepsItsInsetsAtFullZoom() {
        let chip = Text("3 issues")
            .opsekStatusLabel(foreground: OpsekColors.warning, background: OpsekColors.accent.opacity(0.14))
        let base = NSHostingView(rootView: chip.fixedSize()).fittingSize
        let zoomed = NSHostingView(rootView: chip.environment(\.opsekUIScale, 1.6).fixedSize()).fittingSize
        XCTAssertGreaterThanOrEqual(base.height, 22)
        XCTAssertEqual(zoomed.height, base.height * 1.6, accuracy: 1.5)
        XCTAssertEqual(zoomed.width, base.width * 1.6, accuracy: 4)
    }

    func testAllFourHeadersHaveProminentTextAtBothZoomLevels() throws {
        for (width, scale): (Int, CGFloat) in [(754, 1), (2194, 1.6)] {
            let frame = NSRect(x: 0, y: 0, width: width, height: 360)
            let table = AuditResultsTable(
                review: DashboardReview(summary: nil), liveResults: [],
                isAuditing: true, expectedCheckCount: 2, onFixFindings: {}
            )
            let host = NSHostingView(rootView: table.environment(\.opsekUIScale, scale))
            let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: true)
            window.contentView = host
            defer { window.contentView = nil }
            host.layoutSubtreeIfNeeded()
            let image = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: image)
            let unit = CGFloat(image.pixelsWide) / CGFloat(width) * scale
            func brightness(_ x: Int, _ y: Int) throws -> CGFloat {
                try XCTUnwrap(image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB)).brightnessComponent
            }
            let fill = try brightness(Int(10 * unit), Int(18 * unit))
            // Sample each column away from borders. Count scan lines with solid text.
            let edges = [0.02, 0.30, 0.55, 0.83, 0.98].map { Int($0 * Double(image.pixelsWide)) }
            for (start, end) in zip(edges, edges.dropFirst()) {
                var lines = 0
                for y in Int(6 * unit)..<Int(30 * unit) {
                    if try (start..<end).contains(where: { abs(try brightness($0, y) - fill) > 0.49 }) {
                        lines += 1
                    }
                }
                XCTAssertGreaterThanOrEqual(CGFloat(lines), 8 * unit, "Column starting at pixel \(start)")
            }
        }
    }

    func testReviewActionUsesAnOrangeOutlineWithoutASolidBlockAtFullZoom() throws {
        let summary = SecurityAuditSummary(results: [
            .init(level: .warning, message: "CIS 2.7.2 - Firewall stealth mode is not enabled", category: .network)
        ])
        let review = DashboardReview(summary: summary)
        XCTAssertEqual(review.fixableCount, 1)
        let table = AuditResultsTable(review: review, liveResults: [], isAuditing: false,
                                      expectedCheckCount: 1, onFixFindings: { XCTFail() })
        let host = NSHostingView(rootView: table.environment(\.opsekUIScale, 1.6).frame(width: 1280, height: 360))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 360),
                              styleMask: .borderless, backing: .buffered, defer: true)
        window.contentView = host
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()
        let image = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: image)
        let pixels = image.pixelsHigh / 360
        // Sample a vertical line through the trailing inset, clear of text and corners.
        var orange = 0
        for offset in 2..<(84 * pixels) {
            let color = try XCTUnwrap(image.colorAt(x: image.pixelsWide - 41 * pixels,
                                                    y: image.pixelsHigh - offset)?.usingColorSpace(.sRGB))
            if color.redComponent - color.blueComponent > 0.30 { orange += 1 }
        }
        XCTAssertGreaterThan(orange, 0)
        XCTAssertLessThanOrEqual(orange, 6 * pixels)
    }

    func testPanelOutlineLeavesTwoPointsOfScanProgressVisible() throws {
        let table = AuditResultsTable(
            review: DashboardReview(summary: nil),
            liveResults: [.init(level: .success, message: "CIS 2.7.1 - Firewall is enabled")],
            isAuditing: true, expectedCheckCount: 2, onFixFindings: {}
        )
        let host = NSHostingView(rootView: table.frame(width: 800, height: 300))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 300),
                              styleMask: .borderless, backing: .buffered, defer: true)
        window.contentView = host
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()
        let image = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: image)
        let pixelsPerPoint = image.pixelsHigh / 300
        func progressHeight(at x: Int) throws -> Int {
            try (1...(5 * pixelsPerPoint)).filter { offset in
                let color = try XCTUnwrap(image.colorAt(x: x, y: image.pixelsHigh - offset)?.usingColorSpace(.sRGB))
                // Use the orange hue rather than an exact RGB triplet across display profiles.
                return color.redComponent - color.blueComponent > 0.5 && color.greenComponent < color.redComponent
            }.count
        }
        XCTAssertEqual(try progressHeight(at: image.pixelsWide / 4), 2 * pixelsPerPoint)
        XCTAssertEqual(try progressHeight(at: image.pixelsWide * 3 / 4), 0)
    }
}
