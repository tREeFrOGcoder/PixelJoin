import Foundation

struct BoardRatio: Equatable, Codable, Sendable, Hashable {
    let w: Int
    let h: Int
    init(_ w: Int, _ h: Int) {
        self.w = w
        self.h = h
    }
    var value: Double { Double(w) / Double(h) }
    var label: String { "\(w):\(h)" }
    var valid: Bool { (1...100).contains(w) && (1...100).contains(h) && (1.0/3...3.0).contains(value) }
    static let portrait = Self(3,4), wide = Self(16,9)
    static let presets: [Self] = [.portrait, Self(4,3), Self(1,1), .wide, Self(9,16), Self(4,5), Self(3,2), Self(2,3)]
}

/// The unit rectangle is completely tiled. Shared boundaries have no thickness
/// until projection to final pixels, including after a codec changes resolution.
struct Board: Codable, Equatable, Sendable {
    var ratio: BoardRatio
    var cells: [CGRect]
    var crops: [Framing] = []

    init(sizes: [Pixels], ratio: BoardRatio) {
        self.ratio = ratio
        self.cells = Self.ideas(sizes, ratio: ratio).first ?? []
    }

    static func suggested(_ sizes: [Pixels]) -> BoardRatio {
        sizes.filter { $0.width > $0.height }.count > sizes.count / 2 ? .init(4,3) : .portrait
    }

    func checked(for sizes: [Pixels]) -> Board {
        if !ratio.valid { return Board(sizes: sizes, ratio: Self.suggested(sizes)) }
        var copy = self
        if cells.count != sizes.count || !isPartition {
            copy.cells = Self.ideas(sizes, ratio: ratio)[0]
        }
        if crops.count != sizes.count {
            copy.crops = sizes.indices.map { crop(at: $0) }
        }
        return copy
    }

    func crop(at i: Int) -> Framing { crops.indices.contains(i) ? crops[i] : Framing() }

    private var isPartition: Bool {
        var area = 0.0
        for (i, c) in cells.enumerated() {
            guard c.origin.x >= -1e-9, c.origin.y >= -1e-9, c.maxX <= 1.000000001, c.maxY <= 1.000000001,
                  c.size.width > 0, c.size.height > 0, c.width * c.height >= 0.49999 / Double(cells.count) else { return false }
            for other in cells.prefix(i) {
                let overlap = c.intersection(other)
                if !overlap.isNull && overlap.width * overlap.height > 1e-9 { return false }
            }
            area += c.width * c.height
        }
        return abs(area - 1) < 1e-8
    }

    /// Every strip gets a share proportional to its photo count. Vary its
    /// direction, the breaks and the split between two independently tiled
    /// regions. Score crops on each source in reading order, including the worst.
    static func ideas(_ sizes: [Pixels], ratio: BoardRatio) -> [[CGRect]] {
        let n = sizes.count
        if n == 0 { return [] }
        let bounds = CGRect(x: 0, y: 0, width: 1, height: 1)
        if n == 1 { return [[bounds]] }
        let aspects = sizes.map { Double($0.width) / Double($0.height) }
        typealias Candidate = (frames: [CGRect], cost: Double)
        func score(_ frames: [CGRect], start: Int) -> Double {
            var sum = 0.0, worst = 0.0
            for (i, c) in frames.enumerated() {
                let shape = c.width * ratio.value / c.height
                let loss = log(shape / min(3, max(1/3, aspects[start+i])))
                let thin = max(0, abs(log(shape)) - 1.1)
                sum += loss*loss + thin*thin
                worst = max(worst, abs(loss))
            }
            return sum/Double(frames.count) + 0.36*worst*worst
        }
        func lanes(_ rect: CGRect, count: Int, start: Int, variants: Bool) -> [Candidate] {
            if count == 1 { return [([rect], score([rect], start: start))] }
            var candidates = [Candidate]()
            for rows in [true, false] {
                for k in 1...min(9, count) {
                    let remainder = count % k
                    let phases = remainder > 0 && variants ? [0, k/2, k-1] : [k/2]
                    for phase in phases {
                        var frames = [CGRect]()
                        for lane in 0..<k {
                            let begin = (lane*count + phase)/k
                            let end = ((lane+1)*count + phase)/k
                            let base = CGFloat(begin)/CGFloat(count), band = CGFloat(end-begin)/CGFloat(count)
                            let span = 1/CGFloat(end-begin)
                            for item in begin..<end {
                                let offset = CGFloat(item-begin)*span
                                frames.append(CGRect(x: rect.minX + rect.width*(rows ? offset : base),
                                                     y: rect.minY + rect.height*(rows ? base : offset),
                                                     width: rect.width*(rows ? span : band),
                                                     height: rect.height*(rows ? band : span)))
                            }
                        }
                        candidates.append((frames, score(frames, start: start)))
                    }
                }
            }
            return candidates
        }
        var pool = lanes(bounds, count: n, start: 0, variants: true)
        if n >= 4 {
            for horizontal in [true, false] {
                for count in max(2, n/4)...min(n-2, n-n/4) {
                    let parts = bounds.divided(atDistance: CGFloat(count)/CGFloat(n), from: horizontal ? .minYEdge : .minXEdge)
                    let a = lanes(parts.slice, count: count, start: 0, variants: false)
                    let b = lanes(parts.remainder, count: n-count, start: count, variants: false)
                    let bestA = a.min { $0.cost < $1.cost }!, bestB = b.min { $0.cost < $1.cost }!
                    let cells = bestA.frames + bestB.frames
                    pool.append((cells, score(cells, start: 0)))
                }
            }
        }
        var selected = [[CGRect]]()
        for candidate in pool.sorted(by: { $0.cost < $1.cost }) {
            // Ignore duplicates, including a different traversal of the same grid.
            let cells = candidate.frames
            if selected.contains(where: { other in
                cells.allSatisfy { c in other.contains { r in
                    abs(c.midX-r.midX) + abs(c.midY-r.midY) + abs(c.width-r.width) + abs(c.height-r.height) < 0.0001
                }}
            }) { continue }
            selected.append(cells)
            if selected.count == 5 { break }
        }
        return selected
    }
}

extension Board {
    enum Edge: CaseIterable {
        case left, right, top, bottom
        var vertical: Bool { self == .left || self == .right }
        var leading: Bool { self == .left || self == .top }
        func position(_ r: CGRect) -> CGFloat {
            switch self {
            case .left: r.minX
            case .right: r.maxX
            case .top: r.minY
            case .bottom: r.maxY
            }
        }
        func point(_ r: CGRect) -> CGPoint {
            vertical ? CGPoint(x: position(r), y: r.midY) : CGPoint(x: r.midX, y: position(r))
        }
    }
    struct Seam: Equatable {
        let index: Int
        let edge: Edge
    }

    func seams(at index: Int) -> [Seam] {
        guard cells.indices.contains(index) else { return [] }
        return Edge.allCases.compactMap {
            let p = $0.position(cells[index])
            return p > 1e-8 && p < 1-1e-8 ? Seam(index: index, edge: $0) : nil
        }
    }

    /// Follow overlapping segments through T junctions. Crossing a four-way
    /// junction is optional. A movement always has both an expanding and a
    /// contracting side, and no cell may fall below half its equal share.
    @discardableResult
    mutating func move(_ seam: Seam, by delta: CGFloat, together: Bool, snap: CGFloat) -> CGFloat? {
        guard seams(at: seam.index).contains(seam) else { return nil }
        let vertical = seam.edge.vertical
        let position = seam.edge.position(cells[seam.index])
        func orient(_ r: CGRect) -> CGRect {
            vertical ? r : CGRect(x: r.minY, y: r.minX, width: r.height, height: r.width)
        }
        let boxes = cells.map(orient)
        var lo = boxes[seam.index].minY, hi = boxes[seam.index].maxY
        let touching = boxes.indices.filter {
            min(abs(boxes[$0].minX - position), abs(boxes[$0].maxX - position)) < 1e-8
        }
        var connected = Set<Int>()
        var changed = true
        while changed {
            changed = false
            for i in touching where !connected.contains(i) {
                let b = boxes[i]
                if min(b.maxY, hi) - max(b.minY, lo) > (together ? -1e-8 : 1e-8) {
                    connected.insert(i)
                    lo = min(lo, b.minY)
                    hi = max(hi, b.maxY)
                    changed = true
                }
            }
        }
        var low = 0.0, high = 1.0, left = 0.0, right = 1.0
        for i in connected {
            let b = boxes[i]
            let minimum = min(b.width, max(0.5 / (Double(cells.count) * b.height), 0.35 / sqrt(Double(cells.count))))
            if b.minX < position-1e-8 {
                low = max(low, b.minX+minimum)
                left = max(left, b.minX)
            } else {
                high = min(high, b.maxX-minimum)
                right = min(right, b.maxX)
            }
        }
        let raw = position + delta
        var target = min(high, max(low, raw))
        var snapped: CGFloat?
        if snap > 0 {
            var stops = [0.5, 1.0/3, 2.0/3, (left+right)/2]
            for i in boxes.indices where !connected.contains(i) {
                stops += [boxes[i].minX, boxes[i].maxX]
            }
            if let mark = stops.filter({ $0 >= low && $0 <= high && abs(raw-$0) <= snap })
                .min(by: { abs(raw-$0) < abs(raw-$1) }) {
                target = mark
                snapped = mark
            }
        }
        for i in connected {
            let b = boxes[i]
            let end = b.minX < position-1e-8
            let x = end ? b.minX : target
            cells[i] = orient(CGRect(x: x, y: b.minY, width: (end ? target : b.maxX) - x, height: b.height))
        }
        return snapped
    }

    mutating func resize(_ index: Int, larger: Bool, together: Bool = false) {
        for seam in seams(at: index) {
            let box = cells[index]
            let span = seam.edge.vertical ? box.width : box.height
            let delta = (seam.edge.leading == larger ? -1 : 1) * span * 0.075
            move(seam, by: delta, together: together, snap: 0)
        }
    }
}
extension Board {
    struct Suggestion {
        let title: String
        let frames: [CGRect]
    }

    private init(ratio: BoardRatio, cells: [CGRect]) {
        self.ratio = ratio
        self.cells = cells
    }

    /// Include modest offsets alongside exact equal-area solutions. The
    /// optimized variant trades at most 18% of a share for a better crop.
    static func suggestions(_ sizes: [Pixels], ratio: BoardRatio) -> [Suggestion] {
        let equal = ideas(sizes, ratio: ratio)
        guard let first = equal.first else { return [] }
        let n = sizes.count
        var result = [Suggestion(title:"等面积",frames:first)]
        if n == 1 { return result }
        let base = Board(ratio: ratio, cells: first)
        func loss(_ cells: [CGRect]) -> Double {
            var sum = 0.0, worst = 0.0
            for (i,c) in cells.enumerated() {
                let shape = c.width * ratio.value / c.height
                let photo = Double(sizes[i].width) / Double(sizes[i].height)
                let cost = abs(log(shape/photo))
                sum += cost * cost
                worst = max(worst,cost)
            }
            return sum/Double(n) + worst*worst
        }
        func acceptable(_ b: Board) -> Bool {
            b.cells.allSatisfy { abs(Double(n)*$0.width*$0.height - 1) <= 0.180001 }
        }
        func offer(_ name: String, _ cells: [CGRect]) {
            guard result.count < (n == 9 ? 8 : 5), !result.contains(where: { earlier in
                zip(earlier.frames, cells).allSatisfy { a,b in
                    abs(a.midX-b.midX)+abs(a.midY-b.midY)+abs(a.width-b.width)+abs(a.height-b.height) < 0.001
                }
            }) else { return }
            result.append(Suggestion(title:name,frames:cells))
        }
        // Propose small moves of the same connected edges available to users.
        var fitted = base
        let original = loss(first)
        var best = original
        for edge in [Edge.right, .bottom] {
            var staggered = base
            let coordinates = first.map { edge.vertical ? $0.minY : $0.minX }
            let lanes = Set(coordinates.map { Int(($0*10000).rounded()) }).sorted()
            for i in first.indices where edge.position(first[i]) < 1-1e-8 {
                let seam = Seam(index: i, edge: edge)
                let span = edge.vertical ? first[i].width : first[i].height
                if n != 9, abs(edge.position(staggered.cells[i])-edge.position(first[i])) < 1e-8 {
                    let lane = lanes.firstIndex(of: Int((coordinates[i]*10000).rounded())) ?? 0
                    var offset = staggered
                    offset.move(seam, by: (lane.isMultiple(of: 2) ? 0.145 : -0.145)*span, together: false, snap: 0)
                    if acceptable(offset) { staggered = offset }
                }
                let start = fitted
                for step in [-0.17, -0.08, 0.08, 0.17] {
                    var adjusted = start
                    adjusted.move(seam, by: step*span, together: false, snap: 0)
                    if acceptable(adjusted) {
                        let value = loss(adjusted.cells)
                        if value < best { best = value; fitted = adjusted }
                    }
                }
            }
            let breaks = Set(first.indices.filter { edge.position(first[$0]) < 1-1e-8 }.map { i in
                Int(((edge.position(staggered.cells[i])-edge.position(first[i]))*10000).rounded())
            })
            if lanes.count >= 2 && breaks.count > 1 && loss(staggered.cells) <= original+0.22 {
                offer(edge.vertical ? "错行" : "错列",staggered.cells)
            }
        }
        if n == 9 {
            result += nineStyles(ratio: ratio, loss: loss)
            if best < original*0.95 { offer("少裁", fitted.cells) }
            for (i, frames) in equal.dropFirst().enumerated() where loss(frames) < original + 0.2 {
                offer("等分 \(i+2)", frames)
            }
            return result
        }
        if best < original*0.95 {
            offer("少裁",fitted.cells)
            if result.last?.title == "少裁" { result.insert(result.removeLast(), at:1) }
        }
        // On a regular mosaic, turn four short seams around the perimeter.
        // The middle stays still and no long seam runs across the whole page.
        let corners: [(CGFloat,CGFloat,Edge)] = [(0,0,.right),(1,0,.bottom),(1,1,.left),(0,1,.top)]
        if first.allSatisfy({ $0.width < 0.34 && $0.height < 0.34 }) {
            for sign: CGFloat in [1,-1] {
                var ring = base
                for (x,y,edge) in corners {
                    let p = CGPoint(x:x == 0 ? 0.0001 : 0.9999,y:y == 0 ? 0.0001 : 0.9999)
                    guard let i = first.firstIndex(where: { $0.contains(p) }) else { continue }
                    let span = edge.vertical ? first[i].width : first[i].height
                    ring.move(.init(index:i,edge:edge), by:(edge.leading ? -1 : 1)*sign*span*0.15,
                              together:false,snap:0)
                }
                if acceptable(ring), loss(ring.cells) <= original+0.22 {
                    offer(sign > 0 ? "回旋" : "环抱",ring.cells)
                }
            }
        }
        for (i,frames) in equal.dropFirst().enumerated() where loss(frames) < original+0.42 || result.count < 3 {
            offer("等分 \(i+2)", frames)
        }
        return result
    }
}

private extension Board {
    /// Named nine-photo layouts are available independently of the best equal
    /// partition. Rank variants within each family, never filter out a family.
    static func nineStyles(ratio: BoardRatio, loss: ([CGRect]) -> Double) -> [Suggestion] {
        let thirds = CGFloat(1) / 3
        let grid = (0..<9).map { i in
            CGRect(x: CGFloat(i%3)*thirds, y: CGFloat(i/3)*thirds, width: thirds, height: thirds)
        }

        func transpose(_ r: CGRect) -> CGRect {
            CGRect(x: r.minY, y: r.minX, width: r.height, height: r.width)
        }

        // Alternate short cuts within complete bands. Choose two, three or
        // four bands so wide canvases can use 4+5 instead of squeezing a 3×3.
        func staggered(rows: Bool) -> [CGRect] {
            let runs = [[3,3,3], [4,5], [5,4], [2,2,2,3], [2,2,3,2], [2,3,2,2], [3,2,2,2]]
            var best = [CGRect](), cost = Double.infinity
            for run in runs {
                for direction: CGFloat in [1,-1] {
                    var frames = [CGRect]()
                    var y = CGFloat.zero
                    for (band, count) in run.enumerated() {
                        let share = CGFloat(count)/9
                        let height = share * 0.6 + 0.4 / CGFloat(run.count)
                        let width = 1 / CGFloat(count)
                        let shift = direction * (band.isMultiple(of: 2) ? 1 : -1) * width
                            * (run.count == 3 ? 0.145 : 0.085)
                        for i in 0..<count {
                            let start = i == 0 ? 0 : CGFloat(i)*width + shift
                            let end = i == count-1 ? 1 : CGFloat(i+1)*width + shift
                            let r = CGRect(x:start, y:y, width:end-start, height:height)
                            frames.append(rows ? r : transpose(r))
                        }
                        y += height
                    }
                    // Visit staggered columns by row too, so the first three
                    // photos do not jump to the left column on a 3×3 mosaic.
                    if !rows {
                        let columns = frames
                        frames.removeAll(keepingCapacity:true)
                        for item in 0..<(run.max() ?? 0) {
                            var start = 0
                            for length in run {
                                if item < length { frames.append(columns[start+item]) }
                                start += length
                            }
                        }
                    }
                    let value = loss(frames)
                    if value < cost { best = frames; cost = value }
                }
            }
            return best
        }

        // Keep the four short, clockwise turns even when the automatic layout
        // is asymmetric. All four retain the central photo and the input order.
        func windmill(_ direction: CGFloat) -> [CGRect] {
            var ring = Board(ratio:ratio, cells:grid)
            for (i, edge) in [(0,Edge.right), (2,.bottom), (8,.left), (6,.top)] {
                let delta = (edge.leading ? -1 : 1) * direction * thirds * 0.15
                ring.move(Seam(index:i,edge:edge), by:delta, together:false, snap:0)
            }
            return ring.cells
        }

        // A wide pinwheel has two offset axes and four protruding corner
        // photos. Keep a four-photo and a five-photo block instead of forcing
        // portrait photos into a third horizontal strip. Rotate for tall pages.
        func turn() -> [CGRect] {
            func strip(_ cuts: [CGFloat], _ y: CGFloat, _ h: CGFloat) -> [CGRect] {
                zip(cuts, cuts.dropFirst()).map {
                    CGRect(x: $0, y: y, width: $1-$0, height: h)
                }
            }
            let wide: [CGRect] = strip([0,0.25,0.46], 0, 0.45)
                + strip([0.46,0.73,1], 0, 0.48)
                + strip([0,0.23,0.46], 0.45, 0.55)
                + strip([0.46,0.637,0.814,1], 0.48, 0.52)
            var tall: [CGRect] = wide.map { r in
                CGRect(x: 1-r.maxY, y: r.minX, width: r.height, height: r.width)
            }
            tall.sort { $0.minY == $1.minY ? $0.minX < $1.minX : $0.minY < $1.minY }
            var best = windmill(1)
            for frames in [wide, tall] where loss(frames) < loss(best) { best = frames }
            return best
        }

        // Alternative to the inward turns. Two matching pairs flank an
        // interlocking 2+3 core. Transpose for a portrait canvas.
        func embrace() -> [CGRect] {
            var best = windmill(-1)
            var cost = loss(best)
            for vertical in [true,false] {
                for top in [2,3] {
                    var frames = [CGRect]()
                    let side = CGFloat(2)/9
                    let h: CGFloat = top == 2 ? 0.45 : 0.55
                    for x in [0,1-side] {
                        for y in [CGFloat.zero,0.5] {
                            frames.append(CGRect(x:x,y:y,width:side,height:0.5))
                        }
                    }
                    for count in [top,5-top] {
                        let w = (1-2*side) / CGFloat(count)
                        for i in 0..<count {
                            frames.append(CGRect(x:side+CGFloat(i)*w, y:count == top ? 0 : h,
                                                 width:w, height:count == top ? h : 1-h))
                        }
                    }
                    if !vertical { frames = frames.map(transpose) }
                    frames.sort { $0.minY == $1.minY ? $0.minX < $1.minX : $0.minY < $1.minY }
                    let value = loss(frames)
                    if value < cost { best = frames; cost = value }
                }
            }
            return best
        }

        return [
            Suggestion(title:"错行",frames:staggered(rows:true)),
            Suggestion(title:"错列",frames:staggered(rows:false)),
            Suggestion(title:"回旋",frames:turn()),
            Suggestion(title:"环抱",frames:embrace())
        ]
    }
}
