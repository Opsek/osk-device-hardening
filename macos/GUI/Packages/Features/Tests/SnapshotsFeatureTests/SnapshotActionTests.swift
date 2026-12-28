import SwiftUI
import XCTest
@testable import SnapshotsFeature

@MainActor
final class SnapshotActionTests: XCTestCase {
    func testDateAndSizeFollowTheSelectedLocale() {
        let date = Date(timeIntervalSince1970: 1_737_000_000)
        for id in ["en_US", "fr_FR", "es_ES", "pt_PT", "de_DE"] {
            let locale = Locale(identifier: id)
            let expected = date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale))
            XCTAssertEqual(SnapshotsView.displayDate(date, locale: locale), expected, id)
            let size = SnapshotsView.handoffSize(1_572_864, locale: locale)
            XCTAssertTrue(size.hasPrefix(id == "en_US" ? "1.5" : "1,5"), id)
            XCTAssertTrue(size.hasSuffix(id == "fr_FR" ? " Mo" : " MB"), size)
        }
    }

    func testDestructiveControlsDoNotDimTheirInkBeforeHover() throws {
        for scheme in [ColorScheme.light, .dark] {
            let purge = PurgeAllButton(isPurging: false, action: { XCTFail() })
            let delete = TimelineIconButton(systemName: "trash", help: "Delete", destructive: true, action: { XCTFail() })
            try assertOpaqueInk(purge.environment(\.colorScheme, scheme))
            try assertOpaqueInk(delete.environment(\.colorScheme, scheme))
        }
    }

    func testOnlyPurgeLabelUsesRedAtRest() throws {
        for scheme in [ColorScheme.light, .dark] {
            let purge = PurgeAllButton(isPurging: false, action: { XCTFail() })
            let delete = TimelineIconButton(systemName: "trash", help: "Delete", destructive: true, action: { XCTFail() })
            for (index, action) in [AnyView(purge), AnyView(delete)].enumerated() {
                let renderer = ImageRenderer(content: action.environment(\.colorScheme, scheme).fixedSize())
                renderer.scale = 2
                let image = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
                let start = index == 0 ? image.pixelsWide / 2 : 0
                var redPixels = 0
                for y in (image.pixelsHigh / 4)..<(3 * image.pixelsHigh / 4) {
                    for x in start..<(image.pixelsWide - 6) {
                        let pixel = try XCTUnwrap(image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                        if pixel.alphaComponent > 0.95 && pixel.redComponent - pixel.greenComponent > 0.2 {
                            redPixels += 1
                        }
                    }
                }
                if index == 0 { XCTAssertGreaterThan(redPixels, 10) }
                else { XCTAssertEqual(redPixels, 0) }
            }
        }
    }

    private func assertOpaqueInk(_ view: some View, file: StaticString = #filePath, line: UInt = #line) throws {
        let renderer = ImageRenderer(content: view.fixedSize())
        renderer.scale = 2
        let image = NSBitmapImageRep(cgImage: try XCTUnwrap(renderer.cgImage))
        // Ignore antialiased edges and measure only the densest part of the glyphs.
        for y in 0..<image.pixelsHigh {
            for x in 0..<image.pixelsWide where (image.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.95 {
                return
            }
        }
        XCTFail("Enabled destructive controls must use the full foreground opacity", file: file, line: line)
    }
}
