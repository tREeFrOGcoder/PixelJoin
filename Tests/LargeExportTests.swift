import XCTest
import ImageIO
import UniformTypeIdentifiers
@testable import JoinCore

final class LargeExportTests: XCTestCase {
    func testTwoCameraSizeFrames() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PIXELJOIN_LARGE"] == "1",
                          "Run with PIXELJOIN_LARGE=1 for the 97.5 MP test.")
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: folder) }
        let width = 8064, height = 6048
        func makeSource(_ n: Int) throws -> Source {
            let path = folder.appendingPathComponent("camera-\(n).jpg")
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            let ctx = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
            for y in 0..<height {
                ctx.setFillColor(red: CGFloat(n), green: CGFloat(y % 256) / 255, blue: 0.2, alpha: 1)
                ctx.fill(CGRect(x: 0, y: y, width: width, height: 1))
            }
            let dest = try XCTUnwrap(CGImageDestinationCreateWithURL(path as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(dest, try XCTUnwrap(ctx.makeImage()), nil)
            XCTAssertTrue(CGImageDestinationFinalize(dest))
            return try Source(path)
        }
        let inputs = try [0, 1].map { i in try autoreleasepool { try makeSource(i) } }
        let output = folder.appendingPathComponent("large.png")
        try Composer.export(inputs, options: Options(arrangement: .across), to: output)
        let check = try XCTUnwrap(CGImageSourceCreateWithURL(output as CFURL, nil))
        let meta = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(check, 0, nil) as? [CFString: Any])
        XCTAssertEqual(meta[kCGImagePropertyPixelWidth] as? Int, 16128)
        XCTAssertEqual(meta[kCGImagePropertyPixelHeight] as? Int, 6048)
        let opts = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceThumbnailMaxPixelSize: 128] as [CFString: Any]
        XCTAssertNotNil(CGImageSourceCreateThumbnailAtIndex(check, 0, opts as CFDictionary))
        XCTAssertEqual(CGImageSourceGetStatusAtIndex(check, 0), .statusComplete)
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: folder.path).count, 3)
    }
}
