import XCTest
@testable import JoinCore

final class SpacingTests: XCTestCase {
    func testFocusHasNoImplicitGapAndAllEdgesMatch() throws {
        let photos = Array(repeating: Pixels(width: 3024, height: 4032), count: 3)
        for gap in [0, 1, 24, 255, 256] {
            let plan = try CanvasPlan(photos, Options(arrangement: .focus, gap: gap, linked: true))
            let main = plan.tiles[0], second = plan.tiles[1], third = plan.tiles[2]
            let spaces = [main.x, main.y, second.x - main.x - main.size.width, second.y,
                          third.y - second.y - second.size.height, plan.size.width - second.x - second.size.width,
                          plan.size.height - third.y - third.size.height, plan.size.height - main.y - main.size.height]
            XCTAssertEqual(spaces, Array(repeating: gap, count: 8), "four borders and internal seams, \(gap) px")
        }
    }

    func testCreativeLayoutsDoNotClampGapForSmallImages() throws {
        for mode in [Arrangement.cover, .offset, .film, .print] {
            let plan = try CanvasPlan(Array(repeating: Pixels(width: 128, height: 96), count: 4),
                                      Options(arrangement: mode, gap: 64, linked: true))
            let a = plan.tiles[0], b = plan.tiles[1]
            if mode == .cover {
                XCTAssertEqual(b.y - a.y - a.size.height, 64)
            } else if mode == .print {
                let frames = plan.marks.filter { $0.ink == .white }
                XCTAssertEqual(frames[1].x - frames[0].x - frames[0].width, 64)
                XCTAssertEqual(frames[0].x, 64)
                XCTAssertEqual(frames[0].y, 64)
            } else {
                XCTAssertEqual(b.x - a.x - a.size.width, 64, mode.rawValue)
            }
            XCTAssertEqual(plan.bands.first?.start, 64, mode.rawValue)
        }
    }
}

extension SpacingTests {
    func testUnlinkRetainsMarginAndTemplateChangesDontAddPadding() throws {
        let sizes = Array(repeating: Pixels(width: 960, height: 1280), count: 5)
        var controls = Options(gap: 24, linked: true)
        controls.linkSpacing()
        controls.setSpacing(0, outside: false)
        for mode in Arrangement.allCases {
            controls.arrangement = mode
            let framed = try CanvasPlan(sizes, controls)
            XCTAssertEqual(framed.bands[0].start, 24)
            XCTAssertEqual(framed.size.height - framed.bands.last!.start - framed.bands.last!.height, 24)
        }
        controls.setSpacing(40, outside: true)
        XCTAssertEqual(controls.spacing, 0)
        controls.linkSpacing()
        controls.setSpacing(11, outside: true)
        XCTAssertEqual(controls.spacing, 11)
        XCTAssertEqual(controls.margin, 11)
    }
}

extension SpacingTests {
    func testSnapUsesVisibleSlotNotArrayOrder() throws {
        let two = Array(repeating: Pixels(width: 100, height: 100), count: 2)
        let plan = try CanvasPlan(two, Options(arrangement: .across, gap: 20))
        let fit = CanvasFit(plan: plan, viewport: CGSize(width: 220, height: 180))
        XCTAssertEqual(fit.index(at: CGPoint(x: 103, y: 75), tolerance: 12), 0)
        XCTAssertEqual(fit.index(at: CGPoint(x: 118, y: 75), tolerance: 12), 1)
        XCTAssertNil(fit.index(at: CGPoint(x: 118, y: 75), tolerance: 0))
        XCTAssertNil(fit.index(at: CGPoint(x: 142, y: 38), tolerance: 22))
        let reordered = try CanvasPlan(two + two, Options(arrangement: .wings))
        let frame = CanvasFit(plan: reordered, viewport: CGSize(width: 340, height: 300))
        XCTAssertEqual(frame.index(at: CGPoint(x: 170, y: 116), tolerance: 0), 2)
        XCTAssertEqual(frame.index(at: CGPoint(x: 170, y: 182), tolerance: 0), 3)
        XCTAssertEqual(frame.index(at: CGPoint(x: 280, y: 150), tolerance: 0), 1)
    }
}

extension SpacingTests {
    func testLimitsKeepExactSpacingForEachTemplate() throws {
        let sources = Array(repeating: Pixels(width: 6048, height: 8064), count: 8)
        for mode in Arrangement.allCases {
            for preset in QualityPreset.allCases {
                let settings = Options(arrangement: mode, gap: 17, linked: true, encoding: Encoding(preset: preset))
                let layout = try CanvasPlan(sources, settings)
                XCTAssertTrue(layout.fits, "\(mode) \(preset)")
                XCTAssertEqual(layout.bands.first?.start, 17)
                XCTAssertEqual(layout.size.height - layout.bands.last!.start - layout.bands.last!.height, 17)
                for (previous, next) in zip(layout.bands, layout.bands.dropFirst()) {
                    XCTAssertEqual(next.start - previous.start - previous.height, 17)
                }
                if preset == .compact {
                    XCTAssertLessThanOrEqual(max(layout.size.width, layout.size.height), 4096)
                }
                if preset != .original {
                    XCTAssertLessThanOrEqual(layout.size.width * layout.size.height, 48_000_000)
                }
            }
        }
    }
}
