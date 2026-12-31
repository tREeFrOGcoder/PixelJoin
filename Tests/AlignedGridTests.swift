import CoreGraphics
import XCTest
@testable import JoinCore

final class AlignedGridTests: XCTestCase {
    private let portrait = Pixels(width: 3024, height: 4032)
    private let landscape = Pixels(width: 4032, height: 3024)

    func testAlignedGridUsesSameVisibleCellForMixedSources() throws {
        let photos = [portrait, landscape, Pixels(width: 1536, height: 2049),
                      Pixels(width: 1024, height: 768), Pixels(width: 1024, height: 1024),
                      Pixels(width: 2047, height: 1536), portrait, landscape, portrait]
        let options = Options(arrangement: .grid, columns: 3, gap: 15, linked: true)
        let plan = try CanvasPlan(photos, options)
        let cell = try XCTUnwrap(plan.tiles.first?.size)
        XCTAssertEqual(plan.tiles.map(\.size), Array(repeating: cell, count: 9))
        XCTAssertEqual(plan.size, Pixels(width: 3 * cell.width + 60, height: 3 * cell.height + 60))
        for tile in plan.tiles {
            XCTAssertEqual(tile.x, 15 + (tile.index % 3) * (cell.width + 15))
            XCTAssertEqual(tile.y, 15 + (tile.index / 3) * (cell.height + 15))
        }
    }

    func testAlignedGridRemovesSinglePixelSlivers() throws {
        let photos = [portrait, Pixels(width: 3023, height: 4032),
                      Pixels(width: 1512, height: 2016), Pixels(width: 1513, height: 2016)]
        let plan = try CanvasPlan(photos, Options(arrangement: .grid))
        XCTAssertEqual(plan.tiles.map(\.size), Array(repeating: portrait, count: 4))
        XCTAssertEqual(plan.size, Pixels(width: 6048, height: 8064))
    }
}

extension AlignedGridTests {
    func testAutomaticColumnsAndManualOverride() throws {
        var options = Options(arrangement: .grid, columns: 2, autoColumns: true)
        for (n, expected) in [(1,1), (3,2), (4,2), (5,3), (9,3), (10,4), (16,4), (25,5), (30,6)] {
            let plan = try CanvasPlan(Array(repeating: portrait, count: n), options)
            XCTAssertEqual(options.gridColumns(count: n), expected)
            XCTAssertEqual(plan.bands.first?.tiles.count, expected)
        }
        options.autoColumns = false
        XCTAssertEqual(options.gridColumns(count: 9), 2)
        options.columns = 10
        XCTAssertEqual(options.gridColumns(count: 9), 8)
        XCTAssertEqual(options.gridColumns(count: 4), 4)
        let old = Options(arrangement: .grid, columns: 4)
        let saved = try JSONEncoder().encode(old)
        let loaded = try JSONDecoder().decode(Options.self, from: saved)
        XCTAssertEqual(loaded.gridColumns(count: 9), 4)
    }

    func testOnePanoramaDoesNotReshapeEightPortraits() throws {
        let photos = [Pixels(width: 9600, height: 1280)] + Array(repeating: portrait, count: 8)
        let plan = try CanvasPlan(photos, Options(arrangement: .grid, autoColumns: true))
        XCTAssertEqual(plan.tiles.map(\.size), Array(repeating: portrait, count: 9))
        XCTAssertNotNil(plan.tiles[0].crop)
        XCTAssertTrue(plan.tiles.dropFirst().allSatisfy { $0.crop == nil })
    }

    func testSpacingAndCellBoundsSurviveCodecLimitsAndChangesOfOrder() throws {
        let photos = [Pixels(width: 8064, height: 6048), Pixels(width: 6048, height: 8064),
                      landscape, portrait, portrait, landscape, landscape, portrait, landscape]
        for preset in QualityPreset.allCases {
            for style in GapStyle.allCases {
                let options = Options(arrangement: .grid, linked: true, encoding: Encoding(preset: preset),
                                      gapStyle: style, autoColumns: true)
                let plan = try CanvasPlan(photos, options)
                XCTAssertTrue(plan.limited && plan.fits)
                let side = plan.tiles[0].size.width
                let gap = style.pixels(for: plan.size)
                XCTAssertEqual(plan.gap, gap)
                let span = 3 * side + 4 * gap
                XCTAssertEqual(plan.size, Pixels(width: span, height: span))
                let shuffled = try CanvasPlan(photos.reversed(), options)
                for (tile, other) in zip(plan.tiles, shuffled.tiles) {
                    XCTAssertEqual(tile.size, Pixels(width: side, height: side))
                    XCTAssertEqual(tile.x, gap + (tile.index % 3) * (side + gap))
                    XCTAssertEqual(tile.y, gap + (tile.index / 3) * (side + gap))
                    XCTAssertEqual(tile.x, other.x)
                    XCTAssertEqual(tile.y, other.y)
                    XCTAssertEqual(tile.size, other.size)
                }
            }
        }
    }
}
