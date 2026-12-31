import Foundation
import ImageIO
import UniformTypeIdentifiers

enum QualityPreset: String, CaseIterable, Codable, Sendable {
    case original = "原质", balanced = "均衡", compact = "小文件", custom = "自定义"
}

struct Encoding: Equatable, Codable, Sendable {
    var preset: QualityPreset = .original
    var customQuality = 90
    var customEdge = 8192

    var jpeg: Bool { preset != .original }
    var name: String { jpeg ? "JPEG" : "PNG" }
    var suffix: String { jpeg ? "jpg" : "png" }
    var quality: Int {
        switch preset {
        case .original: 100
        case .balanced: 92
        case .compact: 78
        case .custom: min(100, max(45, customQuality))
        }
    }
    var maxEdge: Int {
        switch preset {
        case .original: 131_072
        case .balanced: 8192
        case .compact: 4096
        case .custom: min(16_384, max(1024, customEdge))
        }
    }
    var maxPixels: Int { jpeg ? 48_000_000 : 256_000_000 }
    var summary: String {
        jpeg ? "JPEG · \(quality)% · 长边 ≤ \(maxEdge) px" : "PNG · 无损编码 · 优先原始分辨率"
    }
}

protocol ScanlineWriter: AnyObject {
    func write(_ line: inout [UInt8]) throws
    func finish() throws
}
extension PNGWriter: ScanlineWriter {}

/// JPEG has an independent 48 MP ceiling to bound the ImageIO encoding buffer.
/// Source photos are still staged one at a time, without an intermediate JPEG or PNG.
final class JPEGWriter: ScanlineWriter {
    private let context: CGContext
    private let url: URL
    private let quality: Int
    private var y = 0

    init(url: URL, size: Pixels, space: CGColorSpace, quality: Int) throws {
        let info = CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard size.width * size.height <= 48_000_000,
              let context = CGContext(data: nil, width: size.width, height: size.height,
                                      bitsPerComponent: 8, bytesPerRow: size.width * 4,
                                      space: space, bitmapInfo: info) else { throw JoinError.write }
        self.context = context
        self.url = url
        self.quality = quality
    }

    func write(_ line: inout [UInt8]) throws {
        let bytes = context.width * 4
        guard y < context.height, line.count == bytes + 1, let dest = context.data else { throw JoinError.write }
        try line.withUnsafeBytes { buffer in
            guard let address = buffer.baseAddress else { throw JoinError.write }
            dest.advanced(by: context.bytesPerRow * y).copyMemory(from: address.advanced(by: 1), byteCount: bytes)
        }
        y += 1
    }

    func finish() throws {
        guard y == context.height, let image = context.makeImage(),
              let writer = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw JoinError.write }
        let options = [kCGImageDestinationLossyCompressionQuality: Double(quality) / 100] as CFDictionary
        CGImageDestinationAddImage(writer, image, options)
        guard CGImageDestinationFinalize(writer) else { throw JoinError.write }
    }
}
