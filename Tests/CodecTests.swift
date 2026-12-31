import XCTest
import ImageIO
import UniformTypeIdentifiers
@testable import JoinCore

final class CodecTests: XCTestCase {
    private var work: URL!
    override func setUpWithError() throws {
        work = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: false)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: work) }

    func testExistingSettingsAndCustomFormats() throws {
        let data = Data(#"{"preset":"自定义","customQuality":97,"customEdge":12288}"#.utf8)
        var encoding = try JSONDecoder().decode(Encoding.self, from: data)
        XCTAssertEqual(encoding.name, "JPEG")
        encoding.customCodec = .heic
        XCTAssertEqual(encoding.name, "HEIC")
        XCTAssertEqual(encoding.suffix, "heic")
        XCTAssertEqual(encoding.quality, 97)
        XCTAssertEqual(try JSONDecoder().decode(Encoding.self, from: JSONEncoder().encode(encoding)), encoding)
        let options = Options(paper: .clear, encoding: encoding)
        XCTAssertEqual(options.background, .white)
    }

    func testBayerDNGWithRightRotationAndNoEmbeddedPreview() throws {
        let url = work.appendingPathComponent("generated.dng")
        try DNGFixture.write(to: url)
        let source = try Source(url)
        XCTAssertTrue(source.raw)
        XCTAssertTrue(source.isP3)
        XCTAssertEqual(source.size, Pixels(width: 376, height: 504))
        let thumb = try source.thumbnail(longEdge: 252)
        XCTAssertEqual(thumb.width, 188, accuracy: 1)
        XCTAssertEqual(thumb.height, 252, accuracy: 1)
        let output = work.appendingPathComponent("developed.heic")
        try Composer.export([source], options: Options(encoding: Encoding(preset: .fine)), to: output)
        let final = try Source(output)
        XCTAssertEqual(final.size, source.size)
        XCTAssertTrue(final.isP3)
        let small = try rgb(thumb), rendered = try rgb(final.thumbnail(longEdge: 252))
        XCTAssertEqual(small.count, rendered.count)
        let deviation = zip(small, rendered).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        XCTAssertLessThan(Double(deviation) / Double(small.count), 4.0)
        XCTAssertGreaterThan(Int(small[1]) - Int(small[4 * (thumb.width-1) + 1]), 80)
    }

    func testRotatedCameraJPEGAndMixedFilesRoundTripThroughAllCodecs() throws {
        let raw = work.appendingPathComponent("camera.dng")
        try DNGFixture.write(to: raw)
        let dng = try Source(raw)
        let jpegURL = work.appendingPathComponent("camera.jpg")
        let jpeg = try XCTUnwrap(CGImageDestinationCreateWithURL(jpegURL as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(jpeg, try dng.decoded(), [kCGImagePropertyOrientation: 6] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(jpeg))
        let camera = try Source(jpegURL)
        XCTAssertEqual(camera.orientation, 6)
        XCTAssertEqual(camera.size, Pixels(width: 504, height: 376))
        var photos = [camera,dng]
        for encoding in [Encoding(preset: .fine), Encoding()] {
            let url = work.appendingPathComponent("input." + encoding.suffix)
            try Composer.export([camera], options: Options(encoding: encoding), to: url)
            photos.append(try Source(url))
        }
        for preset in [QualityPreset.original, .balanced, .fine] {
            let options = Options(arrangement: .grid, encoding: Encoding(preset: preset))
            let file = work.appendingPathComponent("mixed." + options.encoding.suffix)
            try Composer.export(photos, options: options, to: file)
            let image = try Source(file)
            XCTAssertTrue(image.isP3)
            XCTAssertEqual(image.size, Pixels(width: 1008, height: 1008))
            let frame = try rgb(image.decoded())
            let r = CGRect(x: 800, y: 679, width: 77, height: 48)
            let crop = try rgb(ExportPixels.read(file, size: image.size, p3: true, rect: r))
            for channel in 0..<3 {
                let index = 4 * (679*1008+800) + channel
                XCTAssertEqual(Int(crop[channel]), Int(frame[index]), accuracy: 2)
            }
        }
    }

    private func rgb(_ image: CGImage) throws -> [UInt8] {
        let w = image.width, h = image.height
        let color = CGColorSpace(name: CGColorSpace.displayP3)!
        let c = try XCTUnwrap(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                    bytesPerRow: w*4, space: color, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return Array(UnsafeBufferPointer(start: c.data!.assumingMemoryBound(to: UInt8.self), count: w*h*4))
    }

    func testHEICWithOddEdgesPreservesP3AndReimports() throws {
        let path = work.appendingPathComponent("p3.png")
        let writer = try PNGWriter(url: path, size: Pixels(width: 607, height: 813),
                                   profile: CGColorSpace(name: CGColorSpace.displayP3)!)
        for y in 0..<813 {
            var line: [UInt8] = [0]
            for x in 0..<607 { line += [UInt8(8+x/3), UInt8(y/4), 82, 255] }
            try writer.write(&line)
        }
        try writer.finish()
        let output = work.appendingPathComponent("out.heic")
        let source = try Source(path)
        try Composer.export([source], options: Options(encoding: Encoding(preset: .fine)), to: output)
        let final = try Source(output)
        XCTAssertEqual(final.size, source.size)
        XCTAssertTrue(final.isP3)
        let pixels = try rgb(final.decoded())
        XCTAssertEqual(Int(pixels[0]), 8, accuracy: 6)
        XCTAssertEqual(Int(pixels[pixels.count - 3]), 203, accuracy: 6)
    }
}
