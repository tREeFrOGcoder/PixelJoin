import CoreGraphics
import Foundation

enum Composer {
    static func unpremultiply(_ p: UnsafeMutablePointer<UInt8>, count: Int) {
        for i in stride(from: 0, to: count, by: 4) {
            let alpha = Int(p[i + 3])
            if alpha > 0, alpha < 255 {
                for j in i..<(i + 3) {
                    p[j] = UInt8(clamping: (Int(p[j]) * 255 + alpha / 2) / alpha)
                }
            }
        }
    }


    static func export(_ sources: [Source], options: Options, to destination: URL,
                       progress: (Double) -> Void = { _ in }) throws {
        var options = options
        if ["jpg", "jpeg"].contains(destination.pathExtension.lowercased()), !options.encoding.lossy {
            options.encoding.preset = .balanced
        }
        let plan = try CanvasPlan(sources.map(\.size), options)
        guard plan.fits else { throw JoinError.oversizedOutput }
        let name = sources.contains(where: \.isP3) ? CGColorSpace.displayP3 : CGColorSpace.sRGB
        guard let space = CGColorSpace(name: name) else { throw JoinError.write }
        let fm = FileManager.default
        let scratch = destination.deletingLastPathComponent()
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: scratch) }
        let partial = scratch.appendingPathComponent("composition." + options.encoding.suffix)
        if let poster = plan.poster {
            try poster.export(sources, size: plan.size, options: options, space: space, to: partial, progress: progress)
            try Task.checkCancellation()
            try fm.moveItem(at: partial, to: destination)
            progress(1)
            return
        }
        let writer: any ScanlineWriter
        if options.encoding.lossy {
            writer = try PhotoWriter(url: partial, size: plan.size, space: space, encoding: options.encoding)
        } else {
            writer = try PNGWriter(url: partial, size: plan.size, profile: space)
        }
        let paper = options.background
        let blank = [UInt8(0)] + Array(repeating: paper.rgba, count: plan.size.width).flatMap { $0 }
        var line = blank
        var y = 0
        var staged = 0
        func report() {
            progress(0.35 * Double(staged) / Double(sources.count) + 0.65 * Double(y) / Double(plan.size.height))
        }
        func writeRows(until end: Int, using rasters: [Raster]) throws {
            while y < end {
                try Task.checkCancellation()
                try line.withUnsafeMutableBytes { (buffer: UnsafeMutableRawBufferPointer) in
                    blank.withUnsafeBytes { buffer.copyMemory(from: $0) }
                    for mark in plan.marks where y >= mark.y && y < mark.y + mark.height {
                        let color = mark.ink.rgba
                        for x in mark.x..<(mark.x + mark.width) {
                            let offset = 1 + x * 4
                            for c in 0..<4 { buffer[offset + c] = color[c] }
                        }
                    }
                    for raster in rasters {
                        try raster.copyRow(at: y, into: buffer)
                    }
                }
                try writer.write(&line)
                y += 1
                if y % max(16, plan.size.height / 160) == 0 { report() }
            }
        }

        // Only one grid row needs temporary rasters at any given time.
        for band in plan.bands {
            try writeRows(until: band.start, using: [])
            try autoreleasepool {
                let rasters = try band.tiles.map { tile in
                    try Task.checkCancellation()
                    let raster = try autoreleasepool {
                        // The print and film borders also form the backing behind transparent inputs.
                        let backing: Paper = options.arrangement == .film ? .black
                            : options.arrangement == .print ? .white : paper
                        return try Raster(source: sources[tile.index], tile: tile, space: space,
                                          paper: backing, directory: scratch)
                    }
                    staged += 1
                    report()
                    return raster
                }
                try writeRows(until: band.start + band.height, using: rasters)
            }
        }
        try writeRows(until: plan.size.height, using: [])
        try Task.checkCancellation()
        try writer.finish()
        try Task.checkCancellation()
        try fm.moveItem(at: partial, to: destination)
        progress(1)
    }
}

/// Decode one photo, then release its full bitmap before starting the next one.
/// The PNG writer consumes the temporary rasters in strictly forward order.
private final class Raster {
    private let tile: CanvasPlan.Tile
    private let handle: FileHandle
    private let path: URL

    init(source: Source, tile: CanvasPlan.Tile, space: CGColorSpace, paper: Paper, directory: URL) throws {
        self.tile = tile
        let path = directory.appendingPathComponent(String(tile.index))
        self.path = path
        let image = try source.decoded()
        let width = tile.size.width, height = tile.size.height
        let stride = 4 * width
        // Preserve straight-alpha RGBA samples directly when ImageIO offers them.
        if tile.crop == nil, tile.size == source.size, paper == .clear, source.orientation == 1, image.bitsPerComponent == 8,
           image.bitsPerPixel == 32, image.bytesPerRow == stride, image.alphaInfo == .last,
           image.byteOrderInfo != .order32Little, image.colorSpace?.name == space.name,
           image.decode == nil, let data = image.dataProvider?.data,
           CFDataGetLength(data) == stride * height {
            try (data as Data).write(to: path)
        } else {
            let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: stride, space: space, bitmapInfo: info),
                  let address = context.data else { throw JoinError.write }
            let bounds = CGRect(x: 0, y: 0, width: width, height: height)
            if paper == .clear {
                context.setBlendMode(.copy)
            } else {
                let color = paper.rgba.map { CGFloat($0) / 255 }
                context.setFillColor(red: color[0], green: color[1], blue: color[2], alpha: 1)
                context.fill(bounds)
            }
            // Scale the oriented image directly from the original, once, at export time.
            if let crop = tile.crop {
                crop.paint(image, size: source.size, transform: source.transform, in: bounds.size, context: context)
            } else {
                context.scaleBy(x: CGFloat(width) / CGFloat(source.size.width),
                                y: CGFloat(height) / CGFloat(source.size.height))
                context.concatenate(source.transform)
                context.interpolationQuality = tile.size == source.size ? .none : .high
                context.setShouldAntialias(false)
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            }
            context.flush()
            try Task.checkCancellation()
            let n = stride * height
            try withExtendedLifetime(context) {
                if paper == .clear, ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo) {
                    Composer.unpremultiply(address.assumingMemoryBound(to: UInt8.self), count: n)
                }
                try Data(bytesNoCopy: address, count: n, deallocator: .none).write(to: path)
            }
        }
        handle = try FileHandle(forReadingFrom: path)
    }

    deinit {
        try? handle.close()
        try? FileManager.default.removeItem(at: path)
    }

    func copyRow(at y: Int, into buffer: UnsafeMutableRawBufferPointer) throws {
        guard y >= tile.y, y < tile.y + tile.size.height else { return }
        let offset = 1 + tile.x * 4
        let count = tile.size.width * 4
        guard let dest = buffer.baseAddress, offset + count <= buffer.count else { throw JoinError.write }
        var readCount = 0
        while readCount < count {
            let n = Darwin.read(handle.fileDescriptor, dest.advanced(by: offset + readCount), count - readCount)
            if n == -1 && errno == EINTR { continue }
            guard n > 0 else { throw JoinError.write }
            readCount += n
        }
    }
}
