import XCTest
import CoreGraphics
@testable import JoinCore

final class OutputPixelTests: XCTestCase {
    func testExactPNGDetailAcrossChunkBoundaries() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: url) }
        let size = Pixels(width: 633, height: 665)
        let space = CGColorSpace(name: CGColorSpace.displayP3)!
        let writer = try PNGWriter(url: url, size: size, profile: space)
        var seed: UInt32 = 51
        var reference = [UInt8]()
        for y in 0..<size.height {
            var row = [UInt8](repeating: 255, count: size.width*4+1)
            for x in 0..<size.width {
                seed = seed &* 1_664_525 &+ 1_013_904_223
                row[4*x+1] = UInt8(truncatingIfNeeded: seed>>24)
                row[4*x+2] = UInt8(truncatingIfNeeded: x)
                row[4*x+3] = UInt8(truncatingIfNeeded: y)
            }
            if y >= 630 { reference += row[(4*582+1)...] }
            try writer.write(&row)
        }
        try writer.finish()
        let region = CGRect(x: 582, y: 630, width: 51, height: 35)
        let patch = try ExportPixels.png(url, size: size, rect: region, space: space)
        XCTAssertEqual(patch.width, 51)
        XCTAssertEqual(patch.height, 35)
        XCTAssertEqual(patch.colorSpace?.name, CGColorSpace.displayP3)
        let data = try XCTUnwrap(patch.dataProvider?.data)
        XCTAssertEqual(data as Data, Data(reference))
    }
}
