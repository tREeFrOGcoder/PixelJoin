import Foundation
import ImageIO
import zlib

enum ExportPixels {
    static func read(_ url: URL, size: Pixels, p3: Bool, rect: CGRect?) throws -> CGImage {
        let bounds = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        if url.pathExtension == "png", size.width * size.height > 36_000_000 {
            guard let space = CGColorSpace(name: p3 ? CGColorSpace.displayP3 : CGColorSpace.sRGB)
            else { throw JoinError.unreadable }
            let step = rect == nil ? max(1, (max(size.width,size.height)+1535)/1536) : 1
            return try png(url, size: size, rect: rect ?? bounds, space: space, step: step)
        }
        let uncached = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, uncached) else { throw JoinError.unreadable }
        if let rect {
            guard bounds.contains(rect),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, uncached),
                  let patch = image.cropping(to: rect) else { throw JoinError.unreadable }
            // Materialize only this region on the worker, so SwiftUI never retains the full image.
            let space = CGColorSpace(name: p3 ? CGColorSpace.displayP3 : CGColorSpace.sRGB)!
            guard let c = CGContext(data: nil, width: patch.width, height: patch.height,
                                    bitsPerComponent: 8, bytesPerRow: patch.width * 4, space: space,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { throw JoinError.write }
            c.draw(patch, in: CGRect(origin: .zero, size: rect.size))
            guard let result = c.makeImage() else { throw JoinError.unreadable }
            return result
        }
        let parameters: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                          kCGImageSourceThumbnailMaxPixelSize: 1536,
                                          kCGImageSourceShouldCacheImmediately: true]
        guard let frame = CGImageSourceCreateThumbnailAtIndex(source, 0, parameters as CFDictionary)
        else { throw JoinError.unreadable }
        return frame
    }

    /// Only for our own non-interlaced RGBA8/Sub output. An enormous PNG can cost 1 GB decoded.
    /// Inflate forward one row at a time and retain only the selected samples, even for edge crops.
    static func png(_ url: URL, size: Pixels, rect: CGRect, space: CGColorSpace, step: Int = 1) throws -> CGImage {
        let w = size.width, h = size.height
        guard step > 0, rect == rect.integral, !rect.isEmpty,
              CGRect(x: 0, y: 0, width: w, height: h).contains(rect) else { throw JoinError.unreadable }
        let width = (Int(rect.width)+step-1)/step, height = (Int(rect.height)+step-1)/step
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        try input.seek(toOffset: 8)
        var stream = z_stream()
        guard inflateInit_(&stream, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
            throw JoinError.unreadable
        }
        defer { inflateEnd(&stream) }
        var pixels = [UInt8]()
        pixels.reserveCapacity(width*height*4)
        let stride = w * 4 + 1
        var row = [UInt8](repeating: 0, count: stride)
        var y = 0, used = 0
        let last = Int(rect.minY) + (height-1) * step
        while y <= last {
            try Task.checkCancellation()
            guard let header = try input.read(upToCount: 8), header.count == 8 else { throw JoinError.unreadable }
            let length = header.prefix(4).reduce(0) { ($0 << 8) + Int($1) }
            guard length <= 131_072, let chunk = try input.read(upToCount: length+4),
                  chunk.count == length+4 else { throw JoinError.unreadable }
            guard header.suffix(4).elementsEqual("IDAT".utf8) else { continue }
            try chunk.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in
                stream.next_in = UnsafeMutablePointer(mutating: buffer.bindMemory(to: UInt8.self).baseAddress)
                stream.avail_in = uInt(length)
                defer { stream.next_in = nil }
                while stream.avail_in > 0 && y <= last {
                    try row.withUnsafeMutableBufferPointer { bytes in
                        stream.next_out = bytes.baseAddress!.advanced(by: used)
                        stream.avail_out = uInt(stride - used)
                        defer { stream.next_out = nil }
                        let status = inflate(&stream, Z_NO_FLUSH)
                        guard status == Z_OK || status == Z_STREAM_END else { throw JoinError.unreadable }
                        used = stride - Int(stream.avail_out)
                        if status == Z_STREAM_END && (used < stride || y < last) { throw JoinError.unreadable }
                        guard used == stride else { return }
                        guard bytes[0] == 1 else { throw JoinError.unreadable }
                        if y >= Int(rect.minY) && (y-Int(rect.minY)).isMultiple(of: step) {
                            let end = Int(rect.maxX)*4+1
                            for i in 5..<max(5,end) { bytes[i] &+= bytes[i-4] }
                            let start = Int(rect.minX)*4+1
                            if step == 1 { pixels.append(contentsOf: bytes[start..<end]) }
                            else {
                                for x in Swift.stride(from: start, to: end, by: step*4) {
                                    pixels.append(contentsOf: bytes[x..<(x+4)])
                                }
                            }
                        }
                        used = 0
                        y += 1
                    }
                }
            }
        }
        guard pixels.count == width*height*4, let provider = CGDataProvider(data: Data(pixels) as CFData),
              let result = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                   bytesPerRow: width*4, space: space,
                                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                                   provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { throw JoinError.unreadable }
        return result
    }
}
