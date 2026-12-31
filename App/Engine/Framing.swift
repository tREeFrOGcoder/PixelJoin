import CoreGraphics
import Foundation

/// Pan is a fraction of the cropped overflow, so a resized slot stays covered.
struct Framing: Equatable, Sendable, Codable {
    var turns = 0
    var zoom = 1.0
    var x = 0.5
    var y = 0.5
    var whole = false

    func oriented(_ size: Pixels) -> Pixels {
        turns.isMultiple(of: 2) ? size : Pixels(width: size.height, height: size.width)
    }

    mutating func rotate() {
        turns = (turns % 4 + 1) % 4
        (x, y) = (1-y, x)
    }

    func photo(_ size: Pixels, in frame: CGSize) -> CGRect {
        let s = oriented(size)
        let w = Double(s.width), h = Double(s.height)
        let scale = whole ? min(frame.width/w, frame.height/h)
                          : max(frame.width/w, frame.height/h) * min(4, max(1,zoom))
        return CGRect(x: (frame.width-w*scale) * (whole ? 0.5 : min(1,max(0,x))),
                      y: (frame.height-h*scale) * (whole ? 0.5 : min(1,max(0,y))),
                      width: w*scale, height: h*scale)
    }

    mutating func pan(_ offset: CGSize, size: Pixels, frame: CGSize) {
        guard !whole else { return }
        let r = photo(size, in: frame)
        if r.width > frame.width+0.001 { x = min(1, max(0, x-offset.width/(r.width-frame.width))) }
        if r.height > frame.height+0.001 { y = min(1, max(0, y-offset.height/(r.height-frame.height))) }
    }

    mutating func magnify(_ factor: Double, anchor: CGPoint, size: Pixels, frame: CGSize) {
        whole = false
        let r = photo(size, in: frame)
        zoom = min(4, max(1, zoom*factor))
        let enlarged = photo(size, in: frame)
        let scale = enlarged.width / max(0.001,r.width)
        let dx = anchor.x + (r.minX - anchor.x)*scale - enlarged.minX
        let dy = anchor.y + (r.minY - anchor.y)*scale - enlarged.minY
        pan(CGSize(width: dx, height: dy), size: size, frame: frame)
    }

    /// The same Quartz operation draws the upright preview and the unmodified
    /// original (whose EXIF transform is applied last) into a bottom-left context.
    func paint(_ image: CGImage, size: Pixels, transform: CGAffineTransform,
               in frame: CGSize, context: CGContext) {
        let rect = photo(size, in: frame)
        let odd = !turns.isMultiple(of: 2)
        let width = odd ? rect.height : rect.width, height = odd ? rect.width : rect.height
        context.saveGState()
        context.clip(to: CGRect(origin: .zero, size: frame))
        context.translateBy(x: rect.midX, y: frame.height - rect.midY)
        context.rotate(by: -Double(turns % 4) * .pi / 2)
        context.translateBy(x: -width/2, y: -height/2)
        context.scaleBy(x: width/Double(size.width), y: height/Double(size.height))
        context.concatenate(transform)
        context.interpolationQuality = .high
        context.setShouldAntialias(false)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        context.restoreGState()
    }
}

enum GapStyle: String, CaseIterable, Codable, Sendable {
    case flush = "无", thin = "细", medium = "中", thick = "粗"
    var percent: String {
        switch self { case .flush: "0"; case .thin: "0.5"; case .medium: "1"; case .thick: "2" }
    }
    func pixels(for size: Pixels) -> Int {
        let units = switch self { case .flush: 0; case .thin: 1; case .medium: 2; case .thick: 4 }
        return (min(size.width,size.height) * units + 100) / 200
    }
}

extension Board {
    func plan(_ sizes: [Pixels], _ options: Options, scale: Double) -> CanvasPlan {
        // Preserve the ratio of the complete file, not just its inner collage.
        let pixels = Double(sizes.reduce(0) { $0 + $1.width * $1.height })
        let unit = sqrt(pixels / Double(ratio.w * ratio.h)) * scale
        let narrow = cells.map(\.width).min()!, shallow = cells.map(\.height).min()!
        let occupied = Double(options.spacing+1)
        let offset = Double(2*options.margin-options.spacing)
        let minimum = max((occupied/narrow + offset)/Double(ratio.w),
                          (occupied/shallow + offset)/Double(ratio.h))
        let multiplier = max(1, Int(unit.rounded()), Int(ceil(minimum-1e-9)))
        let size = Pixels(width: ratio.w*multiplier, height: ratio.h*multiplier)
        let edge = options.margin, gap = options.spacing
        let width = Double(size.width-2*edge+gap), height = Double(size.height-2*edge+gap)
        func px(_ x: Double) -> Int { Int((x+1e-8).rounded()) }
        let tiles = cells.enumerated().map { i, c -> CanvasPlan.Tile in
            let x = px(c.minX*width), y = px(c.minY*height)
            let w = px(c.maxX*width)-x-gap, h = px(c.maxY*height)-y-gap
            return .init(index: i, x: edge + x, y: edge + y, size: Pixels(width: w, height: h), crop: crop(at: i))
        }
        return CanvasPlan(size: size, bands: [.init(start: edge, height: size.height-2*edge, tiles: tiles)])
    }
}
