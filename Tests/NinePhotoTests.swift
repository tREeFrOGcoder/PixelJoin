import XCTest
import CoreGraphics
@testable import JoinCore

final class NinePhotoTests: XCTestCase {
    private let portrait = Pixels(width: 3024, height: 4032)
    private let wide = Pixels(width: 4032, height: 3024)

    func testNinePortraitsKeepEverySubjectAndFillThePage() throws {
        for mode in Arrangement.posters {
            let size = Array(repeating: portrait, count: 9)
            let p = try XCTUnwrap(CanvasPlan(size, Options(arrangement: mode)).poster)
            let areas = p.slots.map { s -> CGFloat in
                let rect = s.rect
                let crop = min(rect.width/3,rect.height/4)/max(rect.width/3,rect.height/4)
                XCTAssertGreaterThan(crop, 0.94, mode.rawValue)
                return rect.width * rect.height / (1000*p.height)
            }
            XCTAssertGreaterThan(areas.min()!, 0.061, mode.rawValue)
            XCTAssertGreaterThan(areas.reduce(0,+), 0.76, mode.rawValue)
        }
    }
}

extension NinePhotoTests {
    /// Count only unoccluded pixels in the real paint pass, including masks, captions and tape.
    func testPaintedNineFrameVisibility() throws {
        let sizes = Array(repeating: Pixels(width: 480, height: 640), count: 9)
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let info = CGImageAlphaInfo.premultipliedLast.rawValue
        let source = try XCTUnwrap(CGContext(data: nil, width: 3, height: 4, bitsPerComponent: 8,
                                              bytesPerRow: 12, space: space, bitmapInfo: info))
        for mode in Arrangement.posters {
            let plan = try CanvasPlan(sizes, Options(arrangement: mode))
            let poster = try XCTUnwrap(plan.poster)
            let w = plan.size.width, h = plan.size.height
            let c = try XCTUnwrap(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                                           bytesPerRow: w*4, space: space, bitmapInfo: info))
            c.translateBy(x: 0, y: CGFloat(h))
            c.scaleBy(x: 1, y: -1)
            poster.paint(in: c, size: plan.size) { i in
                source.setFillColor(red: CGFloat((i+1)*20)/255, green: 1, blue: 254.0/255, alpha: 1)
                source.fill(CGRect(x: 0, y: 0, width: 3, height: 4))
                return (source.makeImage()!, Pixels(width: 3, height: 4), .identity)
            }
            let p = c.data!.assumingMemoryBound(to: UInt8.self)
            var visible = [Int](repeating: 0, count: 9)
            withExtendedLifetime(c) {
                for i in stride(from: 0, to: w*h*4, by: 4) {
                    if p[i+1] == 255 && p[i+2] == 254 && p[i]%20 == 0 && p[i] > 0 && p[i] <= 180 {
                        visible[Int(p[i])/20-1] += 1
                    }
                }
            }
            let fraction = Double(visible.reduce(0,+))/Double(w*h)
            let minimum = poster.slots.enumerated().map { i,slot -> Double in
                let scale = max(slot.rect.width/3,slot.rect.height/4)*poster.scale
                return Double(visible[i])/(12*scale*scale)
            }.min()!
            print("Nine \(mode.rawValue) fill \(fraction), minimum visible fraction \(minimum)")
            XCTAssertGreaterThan(fraction, 0.75, mode.rawValue)
            XCTAssertGreaterThan(minimum, 0.90, mode.rawValue)
        }
    }

    func testMixedRatiosAndWholePhotoLayouts() throws {
        let square = Pixels(width: 2650, height: 2650)
        let mixed = [portrait,wide,wide,square,portrait,wide,portrait,square,portrait]
        for sizes in [mixed,Array(repeating:portrait,count:9),Array(repeating:wide,count:9)] {
            for mode in Arrangement.adaptive {
                let plan = try CanvasPlan(sizes, Options(arrangement:mode, gap:17, linked:true))
                for tile in plan.tiles {
                    let s = sizes[tile.index]
                    let expected = Double(s.width)/Double(s.height)
                    let actual = Double(tile.size.width)/Double(tile.size.height)
                    XCTAssertEqual(expected,actual,accuracy:0.003)
                    XCTAssertGreaterThan(Double(tile.size.width*tile.size.height)/Double(plan.size.width*plan.size.height),
                                         0.032, mode.rawValue)
                }
                XCTAssertEqual(plan.tiles.map(\.x).min(),17)
                XCTAssertEqual(plan.tiles.map { $0.x + $0.size.width }.max(),plan.size.width-17)
                for a in plan.tiles {
                    for b in plan.tiles where b.index < a.index {
                        let dx = max(a.x-b.x-b.size.width,b.x-a.x-a.size.width)
                        let dy = max(a.y-b.y-b.size.height,b.y-a.y-a.size.height)
                        XCTAssertGreaterThanOrEqual(max(dx,dy),17)
                    }
                }
            }
            for mode in Arrangement.posters {
                for ratio in [nil] + PosterRatio.allCases.map(Optional.some) {
                    let o = Options(arrangement: mode, ratio: ratio)
                    let poster = try XCTUnwrap(CanvasPlan(sizes,o).poster)
                    for (i,s) in poster.slots.enumerated() {
                        let sx = s.rect.width/CGFloat(sizes[i].width), sy = s.rect.height/CGFloat(sizes[i].height)
                        XCTAssertGreaterThanOrEqual(min(sx,sy)/max(sx,sy),0.9399)
                        if ratio == nil {
                            XCTAssertGreaterThan(s.rect.width*s.rect.height/(1000*poster.height),0.035,mode.rawValue)
                        }
                    }
                }
            }
        }
    }
}

extension NinePhotoTests {
    func testLongColumnKeepsWidthEvenAfterSelectingSquare() throws {
        let photos = Array(repeating: portrait, count: 9)
        for mode in Arrangement.posters {
            var options = Options(arrangement: mode, ratio: .square, wholePhotos: true, composition: .double)
            let poster = try XCTUnwrap(CanvasPlan(photos,options).poster)
            XCTAssertGreaterThan(poster.height, 2600)
            XCTAssertGreaterThan(poster.slots.map(\.rect.width).min()!, 370)
            options.composition = .balanced
            XCTAssertEqual(try CanvasPlan(photos,options).poster?.height, 1000)
        }
    }
}

extension NinePhotoTests {
    func testGapsAreAddedOutsideOriginalPixels() throws {
        let nine = Array(repeating: portrait, count: 9)
        for gap in [0, 17, 256] {
            let plan = try CanvasPlan(nine, Options(arrangement: .smart, gap: gap, linked: true))
            XCTAssertEqual(plan.size, Pixels(width: 3*3024 + 4*gap, height: 3*4032 + 4*gap))
            XCTAssertTrue(plan.tiles.allSatisfy { $0.size == portrait })
        }
    }
}
