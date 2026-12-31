#if DEBUG && targetEnvironment(simulator)
import UIKit
import ImageIO
import UniformTypeIdentifiers

/// Synthetic originals exercise the real ImageIO thumbnail path, including
/// quarter-turn metadata. No photo library or bundled camera files required.
enum CameraFixture {
    static func write(index: Int, art: UIImage, to url: URL) throws {
        let side = index == 7 ? 3072 : 6144
        let w = side, h = side*3/4
        guard let image = art.cgImage,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w*4,
                                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw JoinError.write }
        let exif = [1, 6, 1, 1, 8, 1, 3, 1, 1][index]
        // Store raw pixels in camera orientation. A double EXIF transform
        // would make the sea or mountains turn sideways in the screenshot.
        let tall = exif == 6 || exif == 8
        let a = CGFloat(tall ? h : w), b = CGFloat(tall ? w : h)
        c.translateBy(x:CGFloat(w)/2, y:CGFloat(h)/2)
        c.rotate(by:exif == 6 ? .pi/2 : exif == 8 ? -.pi/2 : exif == 3 ? .pi : 0)
        let scale = max(a/CGFloat(image.width), b/CGFloat(image.height))
        let rw = CGFloat(image.width)*scale, rh = CGFloat(image.height)*scale
        c.draw(image,in:CGRect(x:-rw/2,y:-rh/2,width:rw,height:rh))
        guard let source = c.makeImage() else { throw JoinError.write }
        CGImageDestinationAddImage(destination, source, [kCGImageDestinationLossyCompressionQuality: 0.9,
                                                        kCGImagePropertyOrientation: exif] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw JoinError.write }
    }
}
#endif
