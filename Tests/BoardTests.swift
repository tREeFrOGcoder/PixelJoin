import XCTest
@testable import JoinCore

final class BoardTests: XCTestCase {
    let portraits = Array(repeating: Pixels(width: 3024, height: 4032), count: 9)

    private func assertPartition(_ cells: [CGRect], count: Int, fair: Bool = true,
                                 file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(cells.count, count, file: file, line: line)
        XCTAssertEqual(cells.reduce(0.0) { $0 + $1.width * $1.height }, 1, accuracy: 0.000001, file: file, line: line)
        for (index, cell) in cells.enumerated() {
            XCTAssertGreaterThanOrEqual(min(cell.minX, cell.minY), -0.000001, file: file, line: line)
            XCTAssertLessThanOrEqual(max(cell.maxX, cell.maxY), 1.000001, file: file, line: line)
            let area = cell.width * cell.height * Double(count)
            if fair { XCTAssertEqual(area, 1, accuracy: 0.000001, file: file, line: line) }
            else { XCTAssertGreaterThanOrEqual(area, 0.49999, file: file, line: line) }
            for other in cells.prefix(index) {
                let overlap = cell.intersection(other)
                XCTAssertTrue(overlap.isNull || overlap.width * overlap.height < 0.000001, file: file, line: line)
            }
        }
    }

    func testIdeasDistributeNinePortraitsEvenlyWithoutDependingOnAThreeByThreeGrid() throws {
        for ratio in BoardRatio.presets {
            let ideas = Board.ideas(portraits, ratio: ratio)
            XCTAssertGreaterThanOrEqual(ideas.count, 3)
            for cells in ideas { assertPartition(cells, count: 9) }
            let cells = try XCTUnwrap(ideas.first)
            let visibility = cells.map { c -> Double in
                let r = c.width / c.height * ratio.value / 0.75
                return min(r, 1/r)
            }
            if ratio == .wide {
                XCTAssertGreaterThan(visibility.reduce(0,+)/9, 0.76)
                XCTAssertGreaterThan(try XCTUnwrap(visibility.min()), 0.65)
            }
            if ratio == .portrait { XCTAssertGreaterThan(try XCTUnwrap(visibility.min()), 0.99) }
        }
    }

    func testBoundaryMovesOnlyTheRightNeighboursAndSnapsBack() throws {
        let initial = Board(sizes: portraits, ratio: .portrait)
        let seam = Board.Seam(index: 0, edge: .right)
        var b = initial
        let moved = b.move(seam, by: 0.09, together: false, snap: 0.01)
        XCTAssertNil(moved)
        XCTAssertGreaterThan(b.cells[0].width, initial.cells[0].width)
        XCTAssertLessThan(b.cells[1].width, initial.cells[1].width)
        XCTAssertEqual(b.cells[3], initial.cells[3])
        assertPartition(b.cells, count: 9, fair: false)
        let aligned = b.move(seam, by: -0.087, together: false, snap: 0.01)
        XCTAssertEqual(try XCTUnwrap(aligned), 1.0/3, accuracy: 0.00001)
        assertPartition(b.cells, count: 9)
        _ = b.move(seam, by: 20, together: true, snap: 0)
        XCTAssertLessThan(b.cells[4].width, initial.cells[4].width)
        assertPartition(b.cells, count: 9, fair: false)
        _ = b.move(.init(index: 0, edge: .bottom), by: 0.2, together: false, snap: 0)
        assertPartition(b.cells, count: 9, fair: false)
    }

    func testRelativeSeamsUseActualOutputShortEdgeEvenWhenEncodingCapsIt() throws {
        for mode in [Arrangement.canvas, .smart, .focus, .grid, .wall, .down, .across] {
            for style in GapStyle.allCases {
                for preset in [QualityPreset.original, .compact] {
                    let options = Options(arrangement: mode, linked: true, encoding: Encoding(preset: preset), gapStyle: style)
                    let plan = try CanvasPlan(portraits, options)
                    let expected = style.pixels(for: plan.size)
                    XCTAssertEqual(plan.gap, expected, accuracy: 1, "\(mode) \(preset)")
                    XCTAssertEqual(plan.bands.first?.start, plan.gap)
                    XCTAssertTrue(plan.fits)
                }
            }
        }
    }
}
extension BoardTests {
    func testRetileDragsAndIntegerProjectionOnOneToThirtyPhotos() throws {
        for n in 1...30 {
            let sizes = (0..<n).map { Pixels(width: 1200+$0%3*980, height: 2400-$0%4*440) }
            for ratio in [BoardRatio.wide, BoardRatio(9,16), BoardRatio(4,3)] {
                var board = Board(sizes: sizes, ratio: ratio)
                assertPartition(board.cells, count: n)
                for i in 0..<20 {
                    let j = (i*7+1)%n
                    if let edge = board.seams(at: j).last {
                        board.move(edge, by: i%2 == 0 ? 1 : -0.27, together: i%3 == 0, snap: i%5 == 0 ? 0.03 : 0)
                    }
                    board.resize(j, larger: i%4 != 0)
                }
                assertPartition(board.cells, count: n, fair: false)
                XCTAssertEqual(board.checked(for: sizes).cells, board.cells)
                let options = Options(arrangement: .canvas, linked: true, encoding: .init(preset: .compact),
                                      board: board, gapStyle: .medium)
                let plan = try CanvasPlan(sizes, options)
                XCTAssertTrue(plan.fits)
                XCTAssertEqual(plan.size.width * ratio.h, plan.size.height * ratio.w)
                XCTAssertEqual(plan.margin, plan.gap)
                let coverWidth = plan.size.width - 2*plan.margin + plan.gap
                let coverHeight = plan.size.height - 2*plan.margin + plan.gap
                var total = 0
                for t in plan.tiles {
                    XCTAssertGreaterThan(min(t.size.width,t.size.height), 0)
                    total += (t.size.width+plan.gap)*(t.size.height+plan.gap)
                    let box = CGRect(x:t.x,y:t.y,width:t.size.width+plan.gap,height:t.size.height+plan.gap)
                    for u in plan.tiles where u.index < t.index {
                        let b = CGRect(x:u.x,y:u.y,width:u.size.width+plan.gap,height:u.size.height+plan.gap)
                        XCTAssertFalse(b.intersects(box))
                    }
                }
                XCTAssertEqual(total,coverWidth*coverHeight)
            }
        }
    }

    func testPanZoomClampAndRotateInSourceCoordinates() throws {
        let frame = CGSize(width: 300, height: 200)
        var c = Framing()
        let size = portraits[0]
        c.magnify(12, anchor: .init(x: 0,y: 0), size: size, frame: frame)
        XCTAssertEqual(c.zoom, 4)
        for _ in 0..<4 {
            c.rotate()
            for delta in [-10000,10000] {
                c.pan(.init(width:delta,height:delta),size:size,frame:frame)
                let r = c.photo(size,in:frame)
                XCTAssertTrue(r.contains(CGRect(origin:.zero,size:frame).insetBy(dx:0.1,dy:0.1)))
            }
        }
        XCTAssertEqual(c.turns, 0)
        c.whole = true
        let full = c.photo(size,in:frame)
        XCTAssertEqual(full.height,200)
        XCTAssertEqual(full.midX,150)
        XCTAssertEqual(full.width,150)
    }
}
extension BoardTests {
    func testGentleVariationsKeepAllPortraitsLargeAndMoreThanFourFifthsVisible() throws {
        let choices = Board.suggestions(portraits, ratio: .portrait)
        XCTAssertEqual(choices.first?.title, "等面积")
        let soft = choices.dropFirst()
        XCTAssertEqual(soft.map(\.title), ["错行","错列","回旋","环抱"])
        for option in soft {
            assertPartition(option.frames, count: 9, fair: false)
            for cell in option.frames {
                XCTAssertGreaterThan(min(cell.width/cell.height, cell.height/cell.width),0.8)
                XCTAssertEqual(cell.width*cell.height*9,1,accuracy:0.18)
            }
            XCTAssertNotEqual(option.frames, choices.first?.frames)
        }
        let landscape = Board.suggestions(portraits,ratio:.init(4,3))
        let fitted = try XCTUnwrap(landscape.first { $0.title == "少裁" })
        let kept = fitted.frames.map { c -> Double in
            let r = (4/3.0) * c.width / c.height / 0.75
            return min(r,1/r)
        }
        XCTAssertGreaterThan(try XCTUnwrap(kept.min()),0.73)
        assertPartition(fitted.frames, count:9, fair:false)
    }
}
extension BoardTests {
    func testProportionalGapsAtTwoAndFourThousandPixels() throws {
        for side in [2000,4000] {
            let sizes = Array(repeating: Pixels(width:side/2,height:side/2), count:4)
            let square = Board(sizes:sizes,ratio:.init(1,1))
            for (style,width) in [(GapStyle.thin,side/200),(.medium,side/100),(.thick,side/50),(.flush,0)] {
                let settings = Options(arrangement:.canvas,linked:true,board:square,gapStyle:style)
                let plan = try CanvasPlan(sizes,settings)
                XCTAssertEqual(plan.size,Pixels(width:side,height:side))
                XCTAssertEqual(plan.gap,width)
                XCTAssertEqual(plan.margin,width)
                let cells = plan.tiles.sorted { $0.y == $1.y ? $0.x < $1.x : $0.y < $1.y }
                let a = cells[0],b = cells[1],c = cells[2],d = cells[3]
                XCTAssertEqual([a.x,a.y,b.x-a.x-a.size.width,c.y-a.y-a.size.height,
                                side-d.x-d.size.width,side-d.y-d.size.height], Array(repeating:width,count:6))
            }
        }
    }

    func testSettingsCompatibilityAndSlotRecovery() throws {
        let original = Options(arrangement:.smart,gap:19,linked:false,outer:36)
        let saved = try JSONEncoder().encode(original)
        let legacy = try JSONDecoder().decode(Options.self,from:saved)
        XCTAssertNil(legacy.board)
        XCTAssertNil(legacy.gapStyle)
        let first = try CanvasPlan(portraits,legacy)
        XCTAssertEqual(first.gap,19)
        XCTAssertEqual(first.margin,36)
        var board = Board(sizes:portraits, ratio:.init(7,5))
        board.crops = [Framing(turns:1,x:1)]
        board.cells[0] = board.cells[1]
        let restored = board.checked(for:portraits)
        assertPartition(restored.cells, count:9)
        XCTAssertEqual(restored.crops.count,9)
        XCTAssertEqual(restored.crops[0].turns,1)
        let encoded = Options(arrangement:.canvas,linked:true,board:restored,gapStyle:.medium)
        XCTAssertEqual(try JSONDecoder().decode(Options.self,from:JSONEncoder().encode(encoded)),encoded)
        let capped = try CanvasPlan(portraits, encoded)
        XCTAssertEqual(capped.size.width*5,capped.size.height*7)
        XCTAssertTrue(capped.fits)
    }

    func testSixteenNineCoverageCalculatedFromProjectedTiles() throws {
        let sizes = Array(repeating:Pixels(width:480,height:640),count:9)
        let choices = Board.suggestions(sizes,ratio:.wide)
        let equal = try XCTUnwrap(choices.first { $0.title == "等面积" })
        let reducedCrop = try XCTUnwrap(choices.first { $0.title == "少裁" })
        XCTAssertEqual(choices.firstIndex { $0.title == "少裁" }, 5)
        for option in [equal, reducedCrop] {
            var board = Board(sizes:sizes,ratio:.wide)
            board.cells = option.frames
            let plan = try CanvasPlan(sizes,Options(arrangement:.canvas,linked:true,board:board,gapStyle:.thin))
            let visible = plan.tiles.map { t -> Double in
                let frame = CGSize(width:t.size.width,height:t.size.height)
                let cover = t.crop!.photo(sizes[t.index],in:frame)
                return min(1,frame.width/cover.width)*min(1,frame.height/cover.height)
            }
            let mean = visible.reduce(0,+)/9
            let least = try XCTUnwrap(visible.min())
            print("16:9", option.title,plan.size.label,plan.gap,mean,least)
            XCTAssertGreaterThan(mean,option.title == "少裁" ? 0.935 : 0.80)
            XCTAssertGreaterThan(least,option.title == "少裁" ? 0.87 : 0.74)
        }
    }
}

extension BoardTests {
    private var nineInputs: [[Pixels]] {
        let landscape = Pixels(width: 6000, height: 4000)
        let shapes = [
            portraits[0], landscape, Pixels(width: 4032, height: 3024),
            Pixels(width: 1179, height: 2556), Pixels(width: 1200, height: 1200)
        ]
        var samples = [portraits, Array(repeating: landscape, count: 9)]
        for seed in 0..<shapes.count {
            samples.append((0..<9).map { shapes[($0 + seed) % shapes.count] })
        }
        return samples
    }

    func testNineNamedLayoutsStayAvailableAcrossShapesAndRatios() throws {
        let expected = ["等面积", "错行", "错列", "回旋", "环抱"]
        for ratio in BoardRatio.presets + [.init(1,3), .init(3,1), .init(7,5)] {
            for sizes in nineInputs {
                let choices = Board.suggestions(sizes, ratio: ratio)
                XCTAssertEqual(choices.prefix(expected.count).map(\.title), expected,
                               "\(ratio.label), first image \(sizes[0].label)")
                var prior = Set<Set<[Int]>>()
                for option in choices {
                    assertPartition(option.frames, count:9, fair:false)
                    let signature = Set(option.frames.map { cell in
                        [cell.minX,cell.minY,cell.width,cell.height].map { Int(($0*1000).rounded()) }
                    })
                    XCTAssertTrue(prior.insert(signature).inserted, "Duplicate layout \(option.title)")
                    for cell in option.frames {
                        XCTAssertEqual(cell.width * cell.height * 9, 1, accuracy: 0.180001)
                    }
                }
            }
        }
    }
}

extension BoardTests {
    func testWideAndTallTurnsAdaptToPhotoDirection() throws {
        let horizontal = Array(repeating: Pixels(width:4032,height:3024), count:9)
        for (sizes,ratio) in [(portraits,BoardRatio.wide), (horizontal,BoardRatio(9,16))] {
            let choices = Board.suggestions(sizes,ratio:ratio)
            for title in ["回旋","环抱"] {
                let option = try XCTUnwrap(choices.first { $0.title == title })
                let aspect = Double(sizes[0].width)/Double(sizes[0].height)
                let visibility = option.frames.map { cell -> Double in
                    let relative = cell.width/cell.height * ratio.value / aspect
                    return min(relative,1/relative)
                }
                XCTAssertGreaterThan(try XCTUnwrap(visibility.min()), 0.60, "\(ratio.label) \(title)")
                XCTAssertGreaterThan(visibility.reduce(0,+)/9, 0.74, "\(ratio.label) \(title)")
            }
        }
    }

    func testEveryNamedLayoutRetainsFramingAndTiledPixelsWhileDragging() throws {
        let sizes = try XCTUnwrap(nineInputs.last)
        for ratio in BoardRatio.presets + [.init(1,3),.init(3,1)] {
            let choices = Board.suggestions(sizes,ratio:ratio)
            var board = Board(sizes:sizes, ratio:ratio)
            let crops = sizes.indices.map { Framing(turns:$0%4,zoom:1.7,x:0.1*Double($0),y:0.9) }
            board.crops = crops
            for option in choices {
                board.cells = option.frames
                for i in sizes.indices {
                    let seam = try XCTUnwrap(board.seams(at:i).last)
                    board.move(seam,by:i%2 == 0 ? 0.2 : -0.25,together:i%3 == 0,snap:0.015)
                }
                assertPartition(board.cells,count:9,fair:false)
                XCTAssertEqual(board.checked(for:sizes),board)
                let settings = Options(arrangement:.canvas,linked:true,encoding:.init(preset:.compact),
                                       board:board,gapStyle:.thick)
                let plan = try CanvasPlan(sizes,settings)
                XCTAssertTrue(plan.fits)
                var cells = [CGRect]()
                for tile in plan.tiles {
                    XCTAssertEqual(tile.crop, crops[tile.index])
                    let rect = CGRect(x:tile.x, y:tile.y, width:tile.size.width+plan.gap,
                                      height:tile.size.height+plan.gap)
                    XCTAssertTrue(cells.allSatisfy { !$0.intersects(rect) })
                    cells.append(rect)
                }
                let total = cells.reduce(0.0) { $0+$1.width*$1.height }
                XCTAssertEqual(total, Double((plan.size.width-plan.gap)*(plan.size.height-plan.gap)))
            }
        }
    }
}
