import XCTest
import ImageIO
import UniformTypeIdentifiers
@testable import JoinCore

final class SevenPhotoTests: XCTestCase {
    /// Same-resolution, texture-rich camera surrogates. This is a reproducible regression
    /// measurement. The compression ratio is not a prediction for a particular photograph.
    func testSevenFrameComparison() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PIXELJOIN_LARGE"] == "1")
        let work = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: work) }
        let w = 1728, h = 2304
        let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
        func frame(_ n: Int) throws -> Source {
            let url = work.appendingPathComponent("input-\(n).png")
            let writer = try PNGWriter(url: url, size: Pixels(width: w, height: h), profile: p3)
            var random = UInt32(n+1)
            func noise() -> Int {
                random = random &* 1_664_525 &+ 1_013_904_223
                return Int(random >> 28) - 8
            }
            var line = [UInt8](repeating: 255, count: w*4+1)
            let wave = (0..<w).map { Int(28*sin(Double($0)/90)) }
            for y in 0..<h {
                for x in 0..<w {
                    let detail = ((x + y*n)/7 % 2)*19
                    let texture = y > 780 + wave[x]*6 ? detail + noise() : 0
                    let key = noise() + texture + wave[x]
                    line[x*4+1] = UInt8(clamping: 38 + x/13 + key + noise()/3)
                    line[x*4+2] = UInt8(clamping: 51 + y/17 + key + noise()/3)
                    line[x*4+3] = UInt8(clamping: 196 - y/16 + key + noise()/3)
                    line[x*4+4] = 255 // The PNG writer applies a reversible filter in-place.
                }
                try writer.write(&line)
            }
            try writer.finish()
            return try Source(url)
        }
        let inputs = try (0..<7).map { try frame($0) }
        func render(_ encoding: Encoding) throws -> URL {
            let url = work.appendingPathComponent(encoding.name+"."+encoding.suffix)
            try Composer.export(inputs, options: Options(encoding: encoding), to: url)
            let size = try Source(url).size
            let bytes = try XCTUnwrap(url.resourceValues(forKeys: [.fileSizeKey]).fileSize)
            print("Seven frames: \(encoding.name) \(encoding.quality) \(size.label) \(bytes) bytes")
            XCTAssertEqual(size, Pixels(width: w, height: 7*h))
            return url
        }
        func load(_ url: URL) throws -> CGContext {
            let source = try Source(url)
            XCTAssertTrue(source.isP3)
            let c = try XCTUnwrap(CGContext(data: nil, width: w, height: h*7, bitsPerComponent: 8,
                                             bytesPerRow: 4*w, space: p3, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            c.draw(try source.decoded(), in: CGRect(x: 0, y: 0, width: w, height: h*7))
            return c
        }
        let png = try render(Encoding())
        let reference = try load(png)
        for encoding in [Encoding(preset: .fine), Encoding(preset: .custom, customQuality: 95, customEdge: 16384)] {
            try autoreleasepool {
                let compressed = try load(render(encoding))
                withExtendedLifetime((reference,compressed)) {
                    let a = reference.data!.assumingMemoryBound(to: UInt8.self)
                    let b = compressed.data!.assumingMemoryBound(to: UInt8.self)
                    var square = 0.0, absolute = 0
                    for i in stride(from: 0, to: w*h*7*4, by: 4) {
                        let dr = Int(a[i])-Int(b[i]), dg = Int(a[i+1])-Int(b[i+1]), db = Int(a[i+2])-Int(b[i+2])
                        let dy = 0.229*Double(dr) + 0.692*Double(dg) + 0.079*Double(db)
                        square += dy*dy
                        absolute += abs(dr) + abs(dg) + abs(db)
                    }
                    let score = 10 * log10(65025 * Double(w*h*7) / square)
                    let mean = Double(absolute)/Double(w*h*7*3)
                    print("Seven frames: \(encoding.name) luma PSNR \(score) dB, mean channel delta \(mean)")
                    XCTAssertGreaterThan(score, 33)
                    XCTAssertLessThan(mean, 6)
                }
            }
        }
    }
}
