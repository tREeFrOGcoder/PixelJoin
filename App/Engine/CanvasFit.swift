import Foundation

struct CanvasFit {
    let box: CGRect
    let factor: CGFloat
    private let tiles: [CanvasPlan.Tile]

    init(plan: CanvasPlan, viewport: CGSize) {
        let w = CGFloat(plan.size.width), h = CGFloat(plan.size.height)
        factor = max(0, min(viewport.width / w, viewport.height / h))
        box = CGRect(x: (viewport.width - w * factor) / 2, y: (viewport.height - h * factor) / 2,
                     width: w * factor, height: h * factor)
        tiles = plan.tiles
    }

    func frame(_ tile: CanvasPlan.Tile) -> CGRect {
        CGRect(x: box.minX + CGFloat(tile.x) * factor, y: box.minY + CGFloat(tile.y) * factor,
               width: CGFloat(tile.size.width) * factor, height: CGFloat(tile.size.height) * factor)
    }

    func frame(for index: Int) -> CGRect? {
        tiles.first { $0.index == index }.map(frame)
    }

    /// Snap only to a nearby edge inside the actual collage. A drop outside always cancels.
    func index(at p: CGPoint, tolerance: CGFloat) -> Int? {
        guard box.contains(p) else { return nil }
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
