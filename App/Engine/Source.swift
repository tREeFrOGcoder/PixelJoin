import Foundation
import CoreImage
import ImageIO
import UniformTypeIdentifiers

struct Source: Sendable {
    let url: URL
    let size: Pixels
    let orientation: Int
    let isP3: Bool
    let raw: Bool
    private static let developer = CIContext(options: [.cacheIntermediates: false])

    init(_ file: URL) throws {
        let image = try Self.open(file)
        guard let props = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
              let type = CGImageSourceGetType(image) as String? else { throw JoinError.unreadable }
        raw = UTType(type)?.conforms(to: .rawImage) == true ||
            (type == UTType.tiff.identifier && props[kCGImagePropertyDNGDictionary] != nil)
        url = file
        if raw {
            // The developer applies the camera crop and EXIF orientation. Never pick a JPEG preview IFD.
            guard let filter = CIRAWFilter(imageURL: file) else { throw JoinError.raw }
            let sensor = filter.nativeSize
            guard sensor.width > 0, sensor.height > 0 else { throw JoinError.raw }
            try Pixels(width: Int(sensor.width), height: Int(sensor.height)).validate()
            guard let frame = filter.outputImage?.extent.integral, !frame.isInfinite, !frame.isEmpty else {
                throw JoinError.raw
            }
            size = Pixels(width: Int(frame.width), height: Int(frame.height))
            try size.validate()
            orientation = 1
            isP3 = true
            return
        }
        guard let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int else { throw JoinError.unreadable }
        let exif = (props[kCGImagePropertyOrientation] as? Int) ?? 1
        guard (1...8).contains(exif) else { throw JoinError.unreadable }
        size = exif < 5 ? Pixels(width: w, height: h) : Pixels(width: h, height: w)
        try size.validate()
        guard CGImageSourceGetStatusAtIndex(image, 0) == .statusComplete else { throw JoinError.unreadable }
        orientation = exif
        let name = props[kCGImagePropertyProfileName] as? String
        isP3 = ["P3", "Adobe RGB", "2020", "ProPhoto"].contains { name?.localizedCaseInsensitiveContains($0) == true }
    }

    private static func open(_ url: URL) throws -> CGImageSource {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options),
              CGImageSourceGetCount(source) > 0,
              let type = CGImageSourceGetType(source) as String?,
              UTType(type)?.conforms(to: .image) == true else { throw JoinError.unreadable }
        return source
    }

    private func develop(longEdge: Int? = nil) throws -> CGImage {
        guard let filter = CIRAWFilter(imageURL: url),
              let space = CGColorSpace(name: CGColorSpace.displayP3) else { throw JoinError.raw }
        if let longEdge {
            filter.scaleFactor = min(1, Float(longEdge) / Float(max(size.width, size.height)))
        }
        guard let rawImage = filter.outputImage,
              let result = Self.developer.createCGImage(rawImage, from: rawImage.extent.integral,
                                                       format: .RGBA8, colorSpace: space),
              longEdge != nil || (result.width == size.width && result.height == size.height)
        else { throw JoinError.raw }
        return result
    }

    func thumbnail(longEdge: Int) throws -> CGImage {
        if raw { return try develop(longEdge: longEdge) }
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
        if raw { return try develop() }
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
