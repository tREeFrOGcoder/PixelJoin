import Foundation
import ImageIO
import UniformTypeIdentifiers

struct Source: Sendable {
    let url: URL
    let size: Pixels
    let orientation: Int
    let isP3: Bool

    init(_ file: URL) throws {
        let image = try Self.open(file)
        guard let props = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int else { throw JoinError.unreadable }
        let exif = (props[kCGImagePropertyOrientation] as? Int) ?? 1
        guard (1...8).contains(exif) else { throw JoinError.unreadable }
        size = exif < 5 ? Pixels(width: w, height: h) : Pixels(width: h, height: w)
        try size.validate()
        guard CGImageSourceGetStatusAtIndex(image, 0) == .statusComplete else { throw JoinError.unreadable }
        url = file
        orientation = exif
        let name = props[kCGImagePropertyProfileName] as? String
        isP3 = name?.localizedCaseInsensitiveContains("P3") == true
    }

    private static func open(_ url: URL) throws -> CGImageSource {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options),
              CGImageSourceGetCount(source) > 0,
              let type = CGImageSourceGetType(source) as String?,
              UTType(type)?.conforms(to: .image) == true else { throw JoinError.unreadable }
        return source
    }

    func thumbnail(longEdge: Int) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longEdge,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let result = CGImageSourceCreateThumbnailAtIndex(try Self.open(url), 0, options as CFDictionary)
        else { throw JoinError.unreadable }
        return result
    }

    func decoded() throws -> CGImage {
        let input = try Self.open(url)
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let image = CGImageSourceCreateImageAtIndex(input, 0, options),
              image.width == (orientation < 5 ? size.width : size.height),
              image.height == (orientation < 5 ? size.height : size.width),
              CGImageSourceGetStatusAtIndex(input, 0) == .statusComplete else { throw JoinError.unreadable }
        return image
    }

    // Quartz uses a bottom-left origin. Each transform maps pixel centers onto pixel centers.
    var transform: CGAffineTransform {
        let w = CGFloat(size.width), h = CGFloat(size.height)
        switch orientation {
        case 2: return .init(a: -1, b: 0, c: 0, d: 1, tx: w, ty: 0)
        case 3: return .init(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h)
        case 4: return .init(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: h)
        case 5: return .init(a: 0, b: -1, c: -1, d: 0, tx: w, ty: h)
        case 6: return .init(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: h)
        case 7: return .init(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0)
        case 8: return .init(a: 0, b: 1, c: -1, d: 0, tx: w, ty: 0)
        default: return .identity
        }
    }
}
