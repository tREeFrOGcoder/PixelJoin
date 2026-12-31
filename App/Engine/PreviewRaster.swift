import CoreGraphics

/// The thumbnail is already oriented. Map both of its pixel axes into the
/// upright source's coordinate system, including rounding on the short side.
/// The source EXIF transform is only used on full-resolution raw decodes.
struct PreviewRaster {
    let image: CGImage
    let size: Pixels

    var transform: CGAffineTransform {
        CGAffineTransform(scaleX: CGFloat(size.width) / CGFloat(image.width),
                          y: CGFloat(size.height) / CGFloat(image.height))
    }

    func paint(_ crop: Framing, in frame: CGSize, context: CGContext) {
        crop.paint(image, size: size, transform: transform, in: frame, context: context)
    }
}
