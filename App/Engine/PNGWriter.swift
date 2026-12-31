import CoreGraphics
import Foundation
import zlib

/// PNG, color type 6, 8-bit RGBA, non-interlaced. All IDAT chunks share one zlib stream.
final class PNGWriter {
    private let output: FileHandle
    private let z = UnsafeMutablePointer<z_stream>.allocate(capacity: 1)
    private let capacity = 128 * 1024
    private let bytes: UnsafeMutablePointer<UInt8>
    private var used = 0
    private let width: Int
    private var remaining: Int
    private var initialized = false

    init(url: URL, size: Pixels, profile: CGColorSpace) throws {
        try Data().write(to: url, options: .withoutOverwriting)
        output = try FileHandle(forWritingTo: url)
        width = size.width
        remaining = size.height
        bytes = .allocate(capacity: capacity)
        z.initialize(to: z_stream())
        guard deflateInit_(z, 3, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK
        else { throw JoinError.write }
        initialized = true
        try output.write(contentsOf: Data([137, 80, 78, 71, 13, 10, 26, 10]))
        let header = big(UInt32(width)) + big(UInt32(remaining)) + Data([8, 6, 0, 0, 0])
        try chunk("IHDR", header)
        if profile.name == CGColorSpace.displayP3 {
            guard let icc = profile.copyICCData() as Data? else { throw JoinError.write }
            var length = compressBound(uLong(icc.count))
            var compressed = Data(count: Int(length))
            let result = compressed.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) in
                icc.withUnsafeBytes { (src: UnsafeRawBufferPointer) in
                    compress2(dst.bindMemory(to: UInt8.self).baseAddress, &length,
                              src.bindMemory(to: UInt8.self).baseAddress, uLong(src.count), 6)
                }
            }
            guard result == Z_OK else { throw JoinError.write }
            try chunk("iCCP", Data("Display P3\0\0".utf8) + compressed.prefix(Int(length)))
        } else {
            try chunk("sRGB", Data([0]))
        }
    }

    deinit {
        if initialized { deflateEnd(z) }
        z.deinitialize(count: 1)
        z.deallocate()
        bytes.deallocate()
    }

    private func big(_ value: UInt32) -> Data {
        withUnsafeBytes(of: value.bigEndian) { Data($0) }
    }

    private func chunk(_ name: String, _ payload: Data) throws {
        let tag = Data(name.utf8)
        let check = tag.withUnsafeBytes { crc32(0, $0.bindMemory(to: UInt8.self).baseAddress, 4) }
        let sum = payload.isEmpty ? check : payload.withUnsafeBytes {
            crc32(check, $0.bindMemory(to: UInt8.self).baseAddress, uInt($0.count))
        }
        try output.write(contentsOf: big(UInt32(payload.count)) + tag + payload + big(UInt32(sum)))
    }

    // Sub is reversible. Filter in reverse order so the previous pixel is still unfiltered.
    func write(_ line: inout [UInt8]) throws {
        guard remaining > 0, line.count == 1 + width * 4 else { throw JoinError.write }
        try line.withUnsafeMutableBufferPointer { buffer in
            buffer[0] = 1
            for i in stride(from: buffer.count - 1, through: 5, by: -1) {
                buffer[i] &-= buffer[i - 4]
            }
            z.pointee.next_in = buffer.baseAddress
            z.pointee.avail_in = uInt(buffer.count)
            defer { z.pointee.next_in = nil }
            while z.pointee.avail_in > 0 { _ = try pump(Z_NO_FLUSH) }
        }
        remaining -= 1
    }

    private func pump(_ flush: Int32) throws -> Bool {
        z.pointee.next_out = bytes.advanced(by: used)
        z.pointee.avail_out = uInt(capacity - used)
        let status = deflate(z, flush)
        guard status == Z_OK || status == Z_STREAM_END else { throw JoinError.write }
        used = capacity - Int(z.pointee.avail_out)
        if used == capacity || (status == Z_STREAM_END && used != 0) {
            try chunk("IDAT", Data(bytes: bytes, count: used))
            used = 0
        }
        return status == Z_STREAM_END
    }

    func finish() throws {
        guard remaining == 0 else { throw JoinError.write }
        while try !pump(Z_FINISH) {}
        try chunk("IEND", Data())
        try output.close()
    }
}
