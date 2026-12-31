import CoreGraphics
import Foundation

struct CanvasFit {
    let box: CGRect
    let factor: CGFloat
    let partitionSize: CGSize
    private let poster: Poster?
    private let tiles: [CanvasPlan.Tile]

    init(plan: CanvasPlan, viewport: CGSize) {
        let w = CGFloat(plan.size.width), h = CGFloat(plan.size.height)
        factor = max(0, min(viewport.width / w, viewport.height / h))
        box = CGRect(x: (viewport.width - w * factor) / 2, y: (viewport.height - h * factor) / 2,
                     width: w * factor, height: h * factor)
        // Board boundaries are normalized inside the outer frame. The final
        // gap is removed from the last cell, so include it in the span.
        let inset = CGFloat(2*plan.margin-plan.gap)
        partitionSize = CGSize(width: (w-inset)*factor, height: (h-inset)*factor)
        tiles = plan.tiles
        poster = plan.poster
    }

    func frame(_ tile: CanvasPlan.Tile) -> CGRect {
        CGRect(x: box.minX + CGFloat(tile.x) * factor, y: box.minY + CGFloat(tile.y) * factor,
               width: CGFloat(tile.size.width) * factor, height: CGFloat(tile.size.height) * factor)
    }

    func frame(for index: Int) -> CGRect? {
        tiles.first { $0.index == index }.map(frame)
    }

    func outline(for index: Int) -> CGPath? {
        guard let poster else { return frame(for: index).map { CGPath(rect: $0, transform: nil) } }
        guard poster.slots.indices.contains(index) else { return nil }
        let slot = poster.slots[index]
        var transform = slot.rotation.concatenating(CGAffineTransform(translationX: box.minX + poster.edge*factor, y: box.minY + poster.edge*factor)
            .scaledBy(x: poster.scale*factor, y: poster.scale*factor))
        return slot.path.copy(using: &transform)
    }

    /// Snap only to a nearby edge inside the actual collage. A drop outside always cancels.
    func index(at p: CGPoint, tolerance: CGFloat) -> Int? {
        guard box.contains(p) else { return nil }
        if poster != nil {
            var near: Int?
            for tile in tiles.reversed() {
                guard let path = outline(for: tile.index) else { continue }
                if path.contains(p) { return tile.index }
                if tolerance > 0, near == nil,
                   path.copy(strokingWithWidth: 2*tolerance, lineCap: .round, lineJoin: .round, miterLimit: 2)
                    .contains(p) { near = tile.index }
            }
            return near
        }
        var best: Int?
        var distance = tolerance * tolerance
        for tile in tiles {
            let rect = frame(tile)
            if rect.contains(p) { return tile.index }
            let dx = max(rect.minX - p.x, p.x - rect.maxX, 0)
            let dy = max(rect.minY - p.y, p.y - rect.maxY, 0)
            let squared = dx * dx + dy * dy
            if tolerance > 0 && squared < distance {
                best = tile.index
                distance = squared
            }
        }
        return best
    }
}
