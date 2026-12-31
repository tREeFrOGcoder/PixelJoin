import XCTest
@testable import JoinCore

final class FeaturedLayoutsTests: XCTestCase {
    private func compose(_ name: String, count: Int) throws -> [CanvasPlan.Tile] {
        let mode = try XCTUnwrap(Arrangement(rawValue: name), "Missing template for \(name)")
        let sizes = Array(repeating: Pixels(width: 1200, height: 1600), count: count)
        let layout = try CanvasPlan(sizes, Options(arrangement: mode, gap: 17, linked: true))
        return layout.tiles.sorted { $0.index < $1.index }
    }

    func testTwoLeadsFlankTheDetailColumn() throws {
        let t = try compose("双翼", count: 4)
        XCTAssertEqual(t[0].size, t[1].size)
        XCTAssertGreaterThan(t[0].size.width, t[2].size.width)
        XCTAssertEqual(t[0].x + t[0].size.width + 17, t[2].x)
        XCTAssertEqual(t[2].x + t[2].size.width + 17, t[1].x)
        XCTAssertEqual(t[2].y + t[2].size.height + 17, t[3].y)
        XCTAssertEqual(t[0].size.height, t[2].size.height + t[3].size.height + 17)
    }

    func testThreeMainImagesStayLarge() throws {
        let t = try compose("三联", count: 6)
        XCTAssertEqual(t[0].size.height, t[1].size.height)
        XCTAssertEqual(t[1].size.height, t[2].size.height)
        XCTAssertGreaterThan(t[0].size.height, t[3].size.height * 2)
        XCTAssertEqual(t[0].size.height, t[3].size.height + t[4].size.height + t[5].size.height + 34)
    }

    func testFeatureRowsAndDiagonal() throws {
        let spread = try compose("双封", count: 5)
        XCTAssertEqual(spread[0].size.width, spread[1].size.width)
        XCTAssertGreaterThan(spread[0].size.width, spread[2].size.width * 2)
        XCTAssertTrue(spread[0].y < spread[2].y && spread[2].y < spread[1].y)
        let t = try compose("对角", count: 4)
        XCTAssertTrue(t[0].x < t[2].x && t[1].x > t[3].x)
        XCTAssertTrue(t[0].size.width > t[2].size.width && t[1].size.width > t[3].size.width)
    }

    func testStairsAndWall() throws {
        let steps = try compose("阶梯", count: 3)
        XCTAssertTrue(steps[0].y < steps[1].y && steps[1].y < steps[2].y)
        let wall = try compose("拼墙", count: 5)
        XCTAssertEqual(wall[0].y, wall[1].y)
        XCTAssertEqual(wall[2].y, wall[4].y)
        XCTAssertEqual(wall[0].y + wall[0].size.height + 17, wall[2].y)
        XCTAssertEqual(wall[1].x + wall[1].size.width, wall[4].x + wall[4].size.width)
    }
}
