import Foundation
import CoreGraphics

extension Poster {
    func export(_ sources: [Source], size: Pixels, options: Options, space: CGColorSpace,
                to url: URL, progress: (Double) -> Void) throws {
        let stride = size.width * 4
        let alpha: CGImageAlphaInfo = options.encoding.lossy ? .noneSkipLast : .premultipliedLast
        let info = alpha.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let c = CGContext(data: nil, width: size.width, height: size.height, bitsPerComponent: 8,
                                bytesPerRow: stride, space: space, bitmapInfo: info),
              let address = c.data else { throw JoinError.write }
        c.translateBy(x: 0, y: CGFloat(size.height))
        c.scaleBy(x: 1, y: -1)
        if paper != .auto {
            let rgba = options.background.rgba.map { CGFloat($0)/255 }
            c.setFillColor(CGColor(srgbRed: rgba[0], green: rgba[1], blue: rgba[2], alpha: rgba[3]))
            c.fill(CGRect(x: 0, y: 0, width: size.width, height: size.height))
        }
        try paint(in: c, size: size) { i in
            try Task.checkCancellation()
            progress(0.67 * Double(i)/Double(sources.count))
            let photo = sources[i]
            return (try photo.decoded(), photo.size, photo.transform)
        }
        c.flush()
        progress(0.67)
        try Task.checkCancellation()
        if options.encoding.lossy {
            guard let output = c.makeImage() else { throw JoinError.write }
            try PhotoWriter.encode(output, to: url, encoding: options.encoding)
        } else {
            let writer = try PNGWriter(url: url, size: size, profile: space)
            var line = [UInt8](repeating: 0, count: stride+1)
            try withExtendedLifetime(c) {
                for y in 0..<size.height {
                    try Task.checkCancellation()
                    line.withUnsafeMutableBytes { dest in
                        let row = dest.baseAddress!.advanced(by: 1)
                        row.copyMemory(from: address.advanced(by: stride*y), byteCount: stride)
                        if options.background == .clear && paper != .auto {
                            Composer.unpremultiply(row.assumingMemoryBound(to: UInt8.self), count: stride)
                        }
                    }
                    try writer.write(&line)
                    if y % 64 == 0 { progress(0.67 + 0.32 * Double(y)/Double(size.height)) }
                }
            }
            try writer.finish()
        }
    }
}
