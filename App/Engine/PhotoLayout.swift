import Foundation

/// A row shares a height, a column shares a width. Including the seams in each
/// subtree's width = aspect * height + offset lets the leaves retain their shapes.
struct PhotoLayout {
    private let index: Int?
    private let row: Bool
    private let parts: [PhotoLayout]
    private let aspect: Double
    private let offset: Double
    private let minimumWidth: Double

    private init(_ index: Int, size: Pixels) {
        self.index = index
        row = false
        parts = []
        aspect = Double(size.width) / Double(size.height)
        offset = 0
        minimumWidth = max(1, aspect)
    }

    private init(row: Bool, parts: [PhotoLayout], gap: Double) {
        if parts.count == 1 { self = parts[0]; return }
        index = nil
        self.row = row
        self.parts = parts
        let seams = Double(parts.count-1)*gap
        if row {
            let a = parts.reduce(0) { $0 + $1.aspect }
            let b = parts.reduce(seams) { $0 + $1.offset }
            aspect = a
            offset = b
            minimumWidth = a * (parts.map { ($0.minimumWidth-$0.offset)/$0.aspect }.max() ?? 1) + b
        } else {
            let a = parts.reduce(0) { $0 + 1/$1.aspect }
            let b = parts.reduce(seams) { $0 - $1.offset/$1.aspect }
            aspect = 1/a
            offset = -b/a
            minimumWidth = parts.map(\.minimumWidth).max() ?? 1
        }
    }

    func height(at width: Double) -> Double { (width-offset)/aspect }

    private func visit(in rect: CGRect, gap: Double, _ handle: (Int,CGRect) -> Void) {
        if let index { handle(index,rect); return }
        var cursor = row ? rect.minX : rect.minY
        for part in parts {
            let child: CGRect
            if row {
                child = CGRect(x: cursor, y: rect.minY, width: part.aspect*rect.height + part.offset, height: rect.height)
                cursor = child.maxX + gap
            } else {
                child = CGRect(x: rect.minX, y: cursor, width: rect.width, height: part.height(at: rect.width))
                cursor = child.maxY + gap
            }
            part.visit(in: child, gap: gap, handle)
        }
    }

    func frames(count: Int, width: Double, gap: Double) -> [CGRect] {
        var frames = Array(repeating: CGRect.zero, count: count)
        visit(in: CGRect(x: 0, y: 0, width: width, height: height(at: width)), gap: gap) { frames[$0] = $1 }
        return frames
    }

    /// Try both reading directions, even counts and aspect-weighted breaks. A lead
    /// panel can face a pair of images or sit above a row. Keep the chosen ordering.
    static func choose(_ sizes: [Pixels], mode: Arrangement, target: Double?, gap: Double = 0, tallLead: Bool = false) -> PhotoLayout {
        let images = sizes.enumerated().map { Self($0.offset, size: $0.element) }
        let n = images.count
        if n == 1 { return images[0] }
        func join(_ row: Bool, _ parts: [Self]) -> Self { Self(row: row, parts: parts, gap: gap) }
        if mode == .doubleColumn {
            var columns = [[Self](),[Self]()], lengths = [0.0,0.0]
            for item in images {
                let column = lengths[0] <= lengths[1] ? 0 : 1
                columns[column].append(item)
                lengths[column] += 1/item.aspect
            }
            return join(true, columns.map { join(false, $0) })
        }

        let lead = mode == .leadPhoto || mode == .editorial
        let weight: Double = lead && n >= 3 ? 3.6 : 1
        let desired = target ?? (tallLead ? 1.75 : sizes.filter { $0.width > $0.height }.count > n/2 ? 0.91 : 1.30)
        var best: Self?
        var bestCost = Double.infinity
        func consider(_ candidate: Self) {
            let width = max(candidate.minimumWidth, 3600)
            let height = candidate.height(at: width)
            let ratio = height/width
            let mismatch = abs(log(ratio/desired))
            // Penalize one postage-sized outlier even if the average area looks good.
            var sum = 0.0, worst = 0.0
            candidate.visit(in: CGRect(x: 0, y: 0, width: width, height: height), gap: gap) { i,r in
                let expected = (i == 0 ? weight : 1) / (Double(n-1)+weight)
                let delta = log(max(0.00001, r.width*r.height/(width*height*expected)))
                sum += delta*delta
                worst = max(worst, -delta)
            }
            let cost = sum/Double(n) + 0.45*worst*worst + (target == nil ? 0.65 : 2.8)*mismatch*mismatch
            if cost < bestCost { bestCost = cost; best = candidate }
        }

        for rows in [true, false] {
            func lanes(_ list: [Self], _ count: Int, weighted: Bool) -> [Self] {
                let weights = list.map { weighted ? sqrt(rows ? $0.aspect : 1/$0.aspect) : 1 }
                let step = weights.reduce(0,+)/Double(count)
                var start = 0, consumed = 0.0, result = [Self]()
                for i in 1...count {
                    let last = list.count - (count-i)
                    var end = start
                    while end < last && (end == start || i == count || consumed + weights[end]*0.5 <= step*Double(i)) {
                        consumed += weights[end]
                        end += 1
                    }
                    result.append(join(rows, Array(list[start..<end])))
                    start = end
                }
                return result
            }
            for weighted in [false,true] {
                for k in 1...min(n, 9) {
                    consider(join(!rows, lanes(images, k, weighted: weighted)))
                }
                if lead && n > 2 {
                    for count in 1...min(3,n-1) {
                        let main = join(rows, [images[0],join(!rows,Array(images[1...count]))])
                        let rest = Array(images.dropFirst(1+count))
                        if rest.isEmpty { consider(main); continue }
                        for k in 1...min(rest.count, 7) {
                            consider(join(!rows, [main]+lanes(rest,k,weighted: weighted)))
                        }
                    }
                }
            }
        }
        return best!
    }

    /// Invert the row/column equations. A seam must never be multiplied by
    /// the source scale, even when a codec forces a smaller final canvas.
    private func widthAtLimit(_ side: Double) -> Double {
        if index != nil { return min(1, aspect)*side }
        if row {
            let maxHeight = parts.map { $0.height(at: $0.widthAtLimit(side)) }.min()!
            return aspect*maxHeight + offset
        }
        return parts.map { $0.widthAtLimit(side) }.min()!
    }

    func plan(_ options: Options, sizes: [Pixels], side: Int) -> CanvasPlan {
        let gap = Double(options.spacing), edge = options.margin
        let width = max(ceil(minimumWidth), widthAtLimit(Double(side)).rounded())
        let height = max(1, Int(self.height(at: width).rounded()))
        let boxes = frames(count: sizes.count, width: width, gap: gap)
        let tiles = boxes.enumerated().map { i,rect -> CanvasPlan.Tile in
            let x = Int(rect.minX.rounded()), y = Int(rect.minY.rounded())
            let w = max(1,Int(rect.maxX.rounded())-x), h = max(1,Int(rect.maxY.rounded())-y)
            return .init(index: i, x: edge+x, y: edge+y, size: Pixels(width:w,height:h))
        }
        return CanvasPlan(size: Pixels(width: Int(width)+2*edge, height:height+2*edge),
                          bands:[.init(start:edge,height:height,tiles:tiles)])
    }
}
