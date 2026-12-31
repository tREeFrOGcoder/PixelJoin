import XCTest
@testable import JoinCore

final class PosterTests: XCTestCase {
    func testEveryPosterHasSelectablePhotoCentersThroughThirty() throws {
        XCTAssertGreaterThanOrEqual(Arrangement.posters.count, 8)
        for mode in Arrangement.posters {
            for ratio in PosterRatio.allCases {
                for n in 1...CanvasPlan.limit {
                    let sizes = (0..<n).map { $0 % 2 == 0 ? Pixels(width: 3024, height: 4032) : Pixels(width: 1400, height: 900) }
                    var settings = Options(arrangement: mode, gap: 11, linked: true)
                    settings.ratio = ratio
                    let plan = try CanvasPlan(sizes, settings)
                    XCTAssertTrue(plan.fits)
                    XCTAssertEqual(plan.tiles.count, n)
                    let actual = Double(plan.size.height - 22) / Double(plan.size.width - 22)
                    XCTAssertEqual(actual, ratio.height / 1000, accuracy: 0.001)
                    let fit = CanvasFit(plan: plan, viewport: CGSize(width: 360, height: 560))
                    for tile in plan.tiles {
                        let r = fit.frame(tile)
                        XCTAssertEqual(fit.index(at: CGPoint(x: r.midX, y: r.midY), tolerance: 0), tile.index,
                                       "\(mode) \(n) \(ratio) \(tile.index)")
                    }
                }
            }
        }
    }

    func testCircularHitAreaAndTiltedCard() throws {
        let size = Pixels(width: 3024, height: 4032)
        for mode in [Arrangement.orbit, .instant] {
            let plan = try CanvasPlan([size], Options(arrangement: mode))
            let fit = CanvasFit(plan: plan, viewport: CGSize(width: 400, height: 500))
            let rect = fit.frame(plan.tiles[0])
            let inside = CGPoint(x: rect.midX, y: rect.midY)
            XCTAssertEqual(fit.index(at: inside, tolerance: 0), 0)
            let corners = [CGPoint(x: rect.minX+1, y: rect.minY+1), CGPoint(x: rect.maxX-1, y: rect.minY+1)]
            XCTAssertTrue(corners.contains { fit.index(at: $0, tolerance: 0) == nil })
        }
    }
}
