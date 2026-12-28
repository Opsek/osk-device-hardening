import SwiftUI
import XCTest
@testable import DesignSystem

@MainActor
final class SurfaceContrastTests: XCTestCase {
    // Relative contrast floors for decorative surfaces, measured after compositing.
    // These are visual regression checks, not accessibility compliance thresholds.
    func testPanelsHeadersAndDividersAreDistinctInBothThemes() throws {
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = try XCTUnwrap(NSAppearance(named: name))
            appearance.performAsCurrentDrawingAppearance {
                let panel = OpsekColors.surfaceElevated
                let base = luminance(panel, over: panel)
                for (color, floor, role) in [
                    (OpsekColors.background, 1.15, "canvas"),
                    (OpsekColors.card2, 1.10, "header"),
                    (OpsekColors.divider, 1.36, "divider"),
                    (OpsekColors.border, 1.60, "panel border"),
                    (OpsekColors.cream, 1.09, "selection")
                ] {
                    let value = luminance(color, over: panel)
                    let ratio = (max(base, value) + 0.05) / (min(base, value) + 0.05)
                    XCTAssertGreaterThanOrEqual(ratio, floor, "\(role) in \(name.rawValue)")
                }
            }
        }
    }

    func testDestructiveLabelsAndSeverityBadgesRemainLegibleInBothThemes() throws {
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = try XCTUnwrap(NSAppearance(named: name))
            appearance.performAsCurrentDrawingAppearance {
                let panel = OpsekColors.surfaceElevated
                let cases: [(Color, Color, Double, String)] = [
                    (OpsekColors.warning, panel, 0, "Warning labels"),
                    (OpsekColors.success, panel, 0.12, "Success badge"),
                    (OpsekColors.success, OpsekColors.card2, 0.12, "Success badge in expanded row"),
                    (OpsekColors.amber1, panel, 0.10, "Strict badge"),
                    (OpsekColors.danger, panel, 0, "Delete actions"),
                    (OpsekColors.danger, panel, 0.14, "Error badge"),
                    (OpsekColors.criticalFg, panel, 0.15, "Critical badge"),
                    (OpsekColors.danger, OpsekColors.card2, 0.1, "Hovered important badge"),
                    (OpsekColors.criticalFg, OpsekColors.card2, 0.15, "Hovered critical badge"),
                    (OpsekColors.danger, OpsekColors.background, 0.08, "Error banner"),
                    (OpsekColors.danger, OpsekColors.background, 0.12, "Settings error")
                ]
                for (ink, surface, tint, role) in cases {
                    let foreground = luminance(ink, over: surface)
                    let base = luminance(ink.opacity(tint), over: surface)
                    let ratio = (max(base, foreground) + 0.05) / (min(base, foreground) + 0.05)
                    XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(role) in \(name.rawValue)")
                }
            }
        }
    }

    func testFilledActionsHaveReadableTextInEveryEnabledState() throws {
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = try XCTUnwrap(NSAppearance(named: name))
            appearance.performAsCurrentDrawingAppearance {
                let palettes = [
                    (OpsekColors.textOnAccent, [OpsekColors.accent, OpsekColors.accentHover, OpsekColors.accentPressed]),
                    (OpsekColors.textOnDanger, [OpsekColors.dangerButtonBg, OpsekColors.dangerButtonHover,
                                               OpsekColors.dangerButtonPressed])
                ]
                for (ink, backgrounds) in palettes {
                    for fill in backgrounds {
                        let a = luminance(ink, over: fill)
                        let b = luminance(fill, over: fill)
                        XCTAssertGreaterThanOrEqual((max(a, b) + 0.05) / (min(a, b) + 0.05), 4.5)
                    }
                }
            }
        }
    }

    func testToolbarOutlineAndLabelContrastOnPanel() throws {
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = try XCTUnwrap(NSAppearance(named: name))
            appearance.performAsCurrentDrawingAppearance {
                let panel = OpsekColors.surfaceElevated
                let base = luminance(panel, over: panel)
                let fill = luminance(OpsekColors.toolbarWash, over: panel)
                let border = luminance(OpsekColors.toolbarOutline, over: panel)
                let ink = luminance(OpsekColors.textPrimary, over: panel)
                XCTAssertGreaterThanOrEqual((max(base, border) + 0.05) / (min(base, border) + 0.05), 3)
                XCTAssertGreaterThanOrEqual((max(fill, ink) + 0.05) / (min(fill, ink) + 0.05), 4.5)
            }
        }
    }

    func testControlsOnTintedAndExpandedSurfaces() throws {
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = try XCTUnwrap(NSAppearance(named: name))
            appearance.performAsCurrentDrawingAppearance {
                let row = OpsekColors.card2
                let selected = OpsekColors.cream
                let mark = luminance(OpsekColors.selectionMark, over: selected)
                let fill = luminance(selected, over: selected)
                XCTAssertGreaterThanOrEqual((max(mark, fill) + 0.05) / (min(mark, fill) + 0.05), 3)
                let cases: [(Color, Color, Color, String)] = [
                    (OpsekColors.amber1, OpsekColors.strictWash, selected, "Strict selected"),
                    (OpsekColors.amber1, OpsekColors.strictWash, row, "Strict hover"),
                    (OpsekColors.amber2, OpsekColors.mediumWash, row, "Medium"),
                    (OpsekColors.low, OpsekColors.lowWash, row, "Low"),
                    (OpsekColors.textPrimary, OpsekColors.line07, row, "Info"),
                    (OpsekColors.textPrimary, OpsekColors.subtlePressed, row, "Pressed banner action"),
                    (OpsekColors.warning, OpsekColors.accent.opacity(0.14), OpsekColors.surfaceElevated, "Issues"),
                    (OpsekColors.textPrimary, Color.clear, row, "Confirmation label")
                ]
                for (foreground, wash, base, label) in cases {
                    let bg = luminance(wash, over: base)
                    let fg = luminance(foreground, over: base)
                    XCTAssertGreaterThanOrEqual((max(bg, fg) + 0.05) / (min(bg, fg) + 0.05), 4.5, label)
                }
            }
        }
    }

    private func luminance(_ color: Color, over surface: Color) -> Double {
        guard let foreground = NSColor(color).usingColorSpace(.sRGB),
              let background = NSColor(surface).usingColorSpace(.sRGB) else {
            XCTFail("Unable to resolve surface colors")
            return 0
        }
        let alpha = foreground.alphaComponent
        func linear(_ channel: KeyPath<NSColor, CGFloat>) -> Double {
            let v = foreground[keyPath: channel] * alpha + background[keyPath: channel] * (1 - alpha)
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(\.redComponent) + 0.7152 * linear(\.greenComponent) + 0.0722 * linear(\.blueComponent)
    }
}
