import Foundation
import ImageIO
import UniformTypeIdentifiers

enum QualityPreset: String, CaseIterable, Codable, Sendable {
    case original = "原质", fine = "精细", balanced = "均衡", compact = "小文件", custom = "自定义"
}

enum PhotoCodec: String, CaseIterable, Codable, Sendable {
    case heic = "HEIC", jpeg = "JPEG"
}

struct Encoding: Equatable, Codable, Sendable {
    var preset: QualityPreset = .original
    var customQuality = 90
    var customEdge = 8192

    var customCodec: PhotoCodec?  // Older settings used JPEG exclusively.
    var lossy: Bool { preset != .original }
    var heic: Bool { preset == .fine || (preset == .custom && customCodec == .heic) }
    var name: String { heic ? "HEIC" : lossy ? "JPEG" : "PNG" }
    var suffix: String { heic ? "heic" : lossy ? "jpg" : "png" }
    var quality: Int {
        switch preset {
        case .original: 100
        case .fine: 95
        case .balanced: 92
        case .compact: 78
        case .custom: min(100, max(45, customQuality))
        }
    }
    var maxEdge: Int {
        switch preset {
        case .original: 131_072
        case .fine: 16_384
        case .balanced: 8192
        case .compact: 4096
        case .custom: min(16_384, max(1024, customEdge))
        }
    }
    var maxPixels: Int { lossy ? 48_000_000 : 256_000_000 }
    var summary: String {
        lossy ? "\(name) · \(quality)% · 长边 ≤ \(maxEdge) px" : "PNG · 无损编码 · 优先原始分辨率"
    }
}

protocol ScanlineWriter: AnyObject {
    func write(_ line: inout [UInt8]) throws
    func finish() throws
}
extension PNGWriter: ScanlineWriter {}

/// Photo encoding has an independent 48 MP ceiling to bound the ImageIO encoding buffer.
/// Source photos are still staged one at a time, without an intermediate JPEG or PNG.
final class PhotoWriter: ScanlineWriter {
    private let context: CGContext
    private let url: URL
    private let encoding: Encoding
    private var y = 0

    init(url: URL, size: Pixels, space: CGColorSpace, encoding: Encoding) throws {
        let info = CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard size.width * size.height <= 48_000_000,
              let context = CGContext(data: nil, width: size.width, height: size.height,
                                      bitsPerComponent: 8, bytesPerRow: size.width * 4,
                                      space: space, bitmapInfo: info) else { throw JoinError.write }
        self.context = context
        self.url = url
        self.encoding = encoding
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
        guard y == context.height, let image = context.makeImage() else { throw JoinError.write }
        try Self.encode(image, to: url, encoding: encoding)
    }

    static func encode(_ image: CGImage, to url: URL, encoding: Encoding) throws {
        let type: UTType = encoding.heic ? .heic : .jpeg
        let failure: JoinError = encoding.heic ? .heic : .write
        guard let writer = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)
        else { throw failure }
        let options = [kCGImageDestinationLossyCompressionQuality: Double(encoding.quality) / 100] as CFDictionary
        CGImageDestinationAddImage(writer, image, options)
        guard CGImageDestinationFinalize(writer),
              let check = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(check, 0, nil) as? [CFString: Any],
              props[kCGImagePropertyPixelWidth] as? Int == image.width,
              props[kCGImagePropertyPixelHeight] as? Int == image.height,
              CGImageSourceGetStatusAtIndex(check, 0) == .statusComplete else { throw failure }
    }
}
