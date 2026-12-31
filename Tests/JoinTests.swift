import XCTest
import ImageIO
import UniformTypeIdentifiers
@testable import JoinCore

final class JoinTests: XCTestCase {
    private var work: URL!
    override func setUpWithError() throws {
        work = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: false)
    }
    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: work)
    }

    private func fixture(_ values: [UInt8], width: Int, alpha: UInt8 = 255, orientation: Int = 1,
                         p3: Bool = false, format: UTType = .png) throws -> Source {
        let url = work.appendingPathComponent(UUID().uuidString)
        let rgba: [UInt8] = values.flatMap { [$0, UInt8(0), UInt8(0), alpha] }
        let space = try XCTUnwrap(CGColorSpace(name: p3 ? CGColorSpace.displayP3 : CGColorSpace.sRGB))
        let provider = try XCTUnwrap(CGDataProvider(data: Data(rgba) as CFData))
        let image = try XCTUnwrap(CGImage(width: width, height: values.count / width,
                    bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                    space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                    provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let dest = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, format.identifier as CFString, 1, nil))
        let options = [kCGImagePropertyOrientation: orientation] as CFDictionary
        CGImageDestinationAddImage(dest, image, options)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
        return try Source(url)
    }

    private func read(_ url: URL) throws -> [UInt8] {
        let image = try Source(url).decoded()
        let w = image.width, h = image.height
        let context = try XCTUnwrap(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                            bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return Array(UnsafeBufferPointer(start: context.data!.assumingMemoryBound(to: UInt8.self), count: w * h * 4))
    }

    @discardableResult
    private func export(_ inputs: [Source], _ o: Options = Options()) throws -> URL {
        let url = work.appendingPathComponent(UUID().uuidString + ".png")
        var last = 0.0
        try Composer.export(inputs, options: o, to: url) { value in
            XCTAssertGreaterThanOrEqual(value, last)
            last = value
        }
        XCTAssertEqual(last, 1)
        return url
    }

    func testEightExifOrientations() throws {
        let expected: [[UInt8]] = [
            [1,2,3,4,5,6], [3,2,1,6,5,4], [6,5,4,3,2,1], [4,5,6,1,2,3],
            [1,4,2,5,3,6], [4,1,5,2,6,3], [6,3,5,2,4,1], [3,6,2,5,1,4]
        ]
        for i in 1...8 {
            let source = try fixture([1,2,3,4,5,6], width: 3, orientation: i, format: .tiff)
            XCTAssertEqual(source.orientation, i)
            let url = try export([source])
            let pixels = try read(url)
            XCTAssertEqual(stride(from: 0, to: pixels.count, by: 4).map { pixels[$0] },
                           expected[i - 1], "EXIF \(i)")
            XCTAssertEqual(try Source(url).size.width, i <= 4 ? 3 : 2)
        }
    }

    func testGridWithOddGapsAndEmptyCell() throws {
        let a = try fixture([1, 2, 3, 4], width: 2), b = try fixture([5, 6, 7], width: 1)
        let c = try fixture([8, 9, 10], width: 3)
        let url = try export([a, b, c], Options(arrangement: .grid, placement: .end, gap: 1, linked: true, sizing: .original))
        XCTAssertEqual(try Source(url).size, Pixels(width: 7, height: 7))
        let pixels = try read(url)
        let expected: [Int: UInt8] = [12:5, 16:1, 17:2, 19:6, 23:3, 24:4, 26:7, 36:8, 37:9, 38:10]
        for i in 0..<49 {
            XCTAssertEqual(pixels[4 * i], expected[i] ?? 0, "pixel \(i)")
            XCTAssertEqual(pixels[4 * i + 3], expected[i] == nil ? 0 : 255)
        }
    }

    func testStripsPreserveAllOpaqueSamples() throws {
        let reds = Array(UInt8.min...UInt8.max)
        let a = try fixture(reds, width: 16)
        for direction in [Arrangement.across, .down] {
            let url = try export([a, a], Options(arrangement: direction))
            let pixels = try read(url)
            let width = direction == .across ? 32 : 16
            XCTAssertEqual(pixels.count, 2 * 256 * 4)
            for n in 0..<512 {
                let value = (n / width % 16) * 16 + (n % width % 16)
                XCTAssertEqual(Array(pixels[4*n...4*n+3]), [UInt8(value), 0, 0, 255])
            }
        }
    }

    func testP3AndAlpha() throws {
        let a = try fixture([255, 0], width: 1, alpha: 128)
        XCTAssertEqual(try read(export([a])), [128,0,0,128, 0,0,0,128])
        XCTAssertEqual(try read(export([a], Options(paper: .white))), [255,127,127,255, 127,127,127,255])
        XCTAssertEqual(try read(export([a], Options(paper: .black))), [128,0,0,255, 0,0,0,255])
        let b = try fixture([255], width: 1, p3: true)
        XCTAssertTrue(b.isP3)
        XCTAssertTrue(try Source(export([b])).isP3)
    }

    func testMultipleIDATChunks() throws {
        var seed: UInt32 = 17
        let random: [UInt8] = (0..<(512 * 512)).map { _ in
            seed = 1664525 &* seed &+ 1013904223
            return UInt8(seed >> 24)
        }
        let src = try fixture(random, width: 512)
        let data = try read(export([src]))
        XCTAssertEqual(stride(from: 0, to: data.count, by: 4).map { data[$0] }, random)
    }

    func testGuardrailsAndCleanup() throws {
        let big = Pixels(width: 8064, height: 6048)
        XCTAssertTrue(try CanvasPlan([big, big], Options()).fits)
        XCTAssertFalse(try CanvasPlan(Array(repeating: big, count: 6), Options(sizing: .original)).fits)
        XCTAssertThrowsError(try CanvasPlan([], Options()))
        XCTAssertThrowsError(try CanvasPlan([Pixels(width: Int.max, height: 2)], Options()))
        let input = try fixture([5], width: 1)
        let destination = work.appendingPathComponent("existing.png")
        try Data([42]).write(to: destination)
        XCTAssertThrowsError(try Composer.export([input], options: Options(), to: destination))
        XCTAssertEqual(try Data(contentsOf: destination), Data([42]))
        try FileManager.default.removeItem(at: input.url)
        XCTAssertThrowsError(try export([input]))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: work.path), ["existing.png"])
    }
}

extension JoinTests {
    func testMatchingPortraitAspectRatios() throws {
        let small = Pixels(width: 1512, height: 2016)
        let large = Pixels(width: 3024, height: 4032)
        for layout in Arrangement.basic {
            let plan = try CanvasPlan([small, large], Options(arrangement: layout))
            XCTAssertEqual(plan.tiles.map(\.size), [large, large])
            XCTAssertEqual(plan.size, layout == .down ? Pixels(width: 3024, height: 8064)
                                                       : Pixels(width: 6048, height: 4032))
            XCTAssertFalse(plan.limited)
        }
        let original = try CanvasPlan([small, large], Options(sizing: .original))
        XCTAssertEqual(original.tiles.map(\.size), [small, large])
        XCTAssertEqual(original.size, Pixels(width: 3024, height: 6048))
        let many = try CanvasPlan(Array(repeating: Pixels(width: 6048, height: 8064), count: 9),
                                  Options(arrangement: .grid, columns: 3))
        XCTAssertTrue(many.fits && many.limited)
        XCTAssertGreaterThan(many.size.width * many.size.height, 255_000_000)
    }

    func testActualAlignedPixelsAfterRotation() throws {
        let a = try fixture([255,255,255,255,255,255], width: 3, orientation: 6, format: .tiff)
        let b = try fixture(Array(repeating: 75, count: 24), width: 4)
        for mode in Arrangement.basic {
            let out = try export([a,b], Options(arrangement: mode))
            let size = try Source(out).size
            let data = try read(out)
            XCTAssertEqual(size, mode == .down ? Pixels(width: 4, height: 12) : Pixels(width: 8, height: 6))
            for i in 0..<(size.width * size.height) {
                let first = mode == .down ? i / 4 < 6 : i % 8 < 4
                XCTAssertEqual(data[4*i], first ? 255 : 75)
                XCTAssertEqual(data[4*i+3], 255)
            }
        }
    }

    func testTemplatesAtEveryPhotoCount() throws {
        let shapes = [Pixels(width: 3024, height: 4032), Pixels(width: 4032, height: 3024),
                      Pixels(width: 1200, height: 1200), Pixels(width: 1179, height: 2556)]
        for n in 1...CanvasPlan.limit {
            let sizes = (0..<n).map { shapes[$0 % shapes.count] }
            for arrangement in Arrangement.allCases {
                let plan = try CanvasPlan(sizes, Options(arrangement: arrangement, gap: 12, linked: true))
                XCTAssertTrue(plan.fits)
                XCTAssertEqual(plan.tiles.map(\.index).sorted(), Array(0..<n))
                for mark in plan.marks {
                    XCTAssertGreaterThanOrEqual(min(mark.x, mark.y), 0)
                    XCTAssertLessThanOrEqual(mark.x + mark.width, plan.size.width)
                    XCTAssertLessThanOrEqual(mark.y + mark.height, plan.size.height)
                }
                for tile in plan.tiles {
                    XCTAssertGreaterThanOrEqual(min(tile.x, tile.y), 0)
                    XCTAssertLessThanOrEqual(tile.x + tile.size.width, plan.size.width)
                    XCTAssertLessThanOrEqual(tile.y + tile.size.height, plan.size.height)
                    // Angled and layered designs can have overlapping bounding boxes.
                    for other in plan.tiles where other.index < tile.index && !arrangement.isPoster {
                        let separated = tile.x >= other.x + other.size.width || other.x >= tile.x + tile.size.width
                            || tile.y >= other.y + other.size.height || other.y >= tile.y + tile.size.height
                        XCTAssertTrue(separated, "\(arrangement) with \(n) images")
                    }
                }
            }
        }
    }

    func testCreativePNGMatchesPreviewGeometry() throws {
        let colors: [UInt8] = [19, 57, 143, 210]
        let images = try colors.map { try fixture(Array(repeating: $0, count: 1200), width: 40) }
        for mode in Arrangement.allCases where mode.creative {
            let options = Options(arrangement: mode)
            let plan = try CanvasPlan(images.map(\.size), options)
            let url = try export(images, options)
            XCTAssertEqual(try Source(url).size, plan.size)
            let data = try read(url)
            for tile in plan.tiles {
                let center = (tile.y + tile.size.height / 2) * plan.size.width + tile.x + tile.size.width / 2
                XCTAssertEqual(data[4*center], colors[tile.index], mode.rawValue)
            }
        }
    }
}

extension JoinTests {
    func testExportedFocusSeamsAreExactlyTheSelectedWidth() throws {
        let images = try [UInt8(25), 70, 120].map { try fixture(Array(repeating: $0, count: 12000), width: 100) }
        for gap in [0, 7] {
            let url = try export(images, Options(arrangement: .focus, gap: gap, linked: true, paper: .white))
            let size = try Source(url).size
            let pixels = try read(url)
            let row = (0..<size.width).map { pixels[4 * (size.width * (gap + 6) + $0)] }
            XCTAssertEqual(row.filter { $0 == 255 }.count, 3 * gap, "left + seam + right")
            let col = (0..<size.height).map { pixels[4 * ($0 * size.width + size.width - gap - 4)] }
            XCTAssertEqual(col.filter { $0 == 255 }.count, 3 * gap, "top + seam + bottom")
        }
    }
}

extension JoinTests {
    func testJpegFileIsEncodedAsJpegAndBakesInTheBackground() throws {
        let path = work.appendingPathComponent("compact.jpg")
        let image = try fixture(Array(repeating: 0, count: 1024), width: 32, alpha: 0)
        try Composer.export([image], options: Options(), to: path)
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(path as CFURL, nil))
        XCTAssertEqual(CGImageSourceGetType(source) as String?, UTType.jpeg.identifier)
        XCTAssertEqual(try read(path).prefix(4).map(Int.init), [255,255,255,255])
    }
}

extension JoinTests {
    func testQualityPresetsOnSameGeneratedSource() throws {
        var seed: UInt32 = 93
        let width = 2048
        let texture: [UInt8] = (0..<(width * 256)).map { i in
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let grain = Int(seed >> 26)
            return UInt8((i / width + (i % width) / 16 + grain) % 256)
        }
        let image = try fixture(texture, width: width)
        var sizes: [QualityPreset: Int] = [:]
        for mode in QualityPreset.allCases {
            var options = Options()
            options.encoding = Encoding(preset: mode, customQuality: 86, customEdge: 1024)
            let url = work.appendingPathComponent("test-\(mode.rawValue)." + options.encoding.suffix)
            try Composer.export([image], options: options, to: url)
            let source = try Source(url)
            let bytes = try Data(contentsOf: url).count
            print("Encoding sample \(mode.rawValue) \(source.size.label) \(bytes) bytes")
            sizes[mode] = bytes
            XCTAssertEqual(source.size, mode == .custom ? Pixels(width: 1024, height: 128) : Pixels(width: width, height: 256))
            let type = CGImageSourceGetType(try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil)))
            XCTAssertEqual(type as String?, mode == .original ? UTType.png.identifier : mode == .fine ? UTType.heic.identifier : UTType.jpeg.identifier)
            let decoded = try read(url)
            XCTAssertLessThan(decoded[0], 85, "JPEG rows should not be flipped")
        }
        XCTAssertLessThan(try XCTUnwrap(sizes[.compact]), try XCTUnwrap(sizes[.balanced]))
        XCTAssertLessThan(try XCTUnwrap(sizes[.balanced]), try XCTUnwrap(sizes[.original]))
    }
}
extension JoinTests {
    func testBoardExifRotationPanAndZoomPixels() throws {
        // Four quadrants survive both the EXIF and the user's clockwise rotation.
        var values = [UInt8]()
        for y in 0..<80 {
            for x in 0..<80 { values.append(UInt8(20 + (y/40)*100 + (x/40)*50)) }
        }
        for orientation in [1, 6] {
            let image = try fixture(values, width: 80, orientation: orientation, format: .tiff)
            var board = Board(sizes: [image.size], ratio: BoardRatio(1,1))
            var expected = orientation == 1 ? [20,70,120,170] : [120,20,170,70]
            for turns in 0...3 {
                board.crops = [Framing(turns: turns)]
                let inputs = Options(arrangement: .canvas, board: board)
                let data = try read(export([image], inputs))
                let offsets: [Int] = [1620, 1660, 4820, 4860]
                let result = offsets.map { Int(data[$0*4]) }
                XCTAssertEqual(result, expected)
                board.crops = [Framing(turns: turns,zoom: 2,x:1,y:0)]
                let close = try read(export([image], Options(arrangement:.canvas,board:board)))
                XCTAssertEqual(Int(close[40*81*4]),expected[1])
                expected = [expected[2],expected[0],expected[3],expected[1]]
            }
        }
    }
}

extension JoinTests {
    func testMixedGridExportHasOnlyTheSelectedGapsAndCentersWholePhotos() throws {
        // Opposite 2:1 shapes give four 16×16 cells. The ramp distinguishes
        // aligning the crop from stretching each original to its slot.
        let ramp = (0..<16).map { UInt8(10 + 15 * $0) }
        let wide = try fixture(Array(repeating: ramp, count: 8).flatMap { $0 }, width: 16)
        let tall = try fixture(ramp.flatMap { Array(repeating: $0, count: 8) }, width: 8)
        let images = [wide, tall, tall, wide]
        for placement in Placement.allCases {
            for whole in [false, true] {
                let options = Options(arrangement: .grid, placement: placement, gap: 3, linked: true, gridWhole: whole)
                let file = try export(images, options)
                let size = try Source(file).size
                XCTAssertEqual(size, Pixels(width: 41, height: 41))
                let image = try read(file)
                var opaque = 0
                for y in 0..<41 {
                    for x in 0..<41 {
                        let index = (y * 41 + x) * 4
                        let u = x % 19 - 3, v = y % 19 - 3
                        let horizontal = (x / 19 == y / 19)
                        let centered = (4..<12).contains(horizontal ? v : u)
                        let visible = u >= 0 && v >= 0 && (!whole || centered)
                        if image[index + 3] == 255 { opaque += 1 }
                        XCTAssertEqual(image[index + 3], visible ? 255 : 0, "pixel \(x), \(y)")
                    }
                }
                XCTAssertEqual(opaque, 4 * 16 * (whole ? 8 : 16))
                let left = image[4 * (11 * 41 + 4)]
                let top = image[4 * (4 * 41 + 30)]
                let expected = ramp[whole ? 1 : placement.inset(8)]
                XCTAssertEqual(Int(left), Int(expected), accuracy: 5)
                XCTAssertEqual(Int(top), Int(expected), accuracy: 5)
            }
        }
    }
}
