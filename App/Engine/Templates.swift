import Foundation

extension CanvasPlan {
    /// Each composition is a sequence of non-overlapping horizontal bands. A band may contain
    /// an asymmetric stack, so the encoder can still release its scratch files as it goes.
    static func creative(_ sizes: [Pixels], _ options: Options, width: Int, height: Int) -> Self {
        let mode = options.arrangement
        let ratios = sizes.map { Double($0.width) / Double($0.height) }
        let count = sizes.count
        let columns = min(count, (mode == .print || mode == .film) && count >= 5 ? 3 : 2)
        let bodyWidth = max(120, width * columns)
        let gap = min(256, max(0, options.gap))
        let unit = max(2, min(height / 12, bodyWidth / 36))
        let space = min(bodyWidth / 12, max(2, unit / 2) + gap)
        let edge = (mode == .offset || mode == .print ? 2 * unit : 0)
            + (options.border ? gap : 0)
        let fullWidth = bodyWidth + edge * 2
        var sections: [Band] = []
        var marks: [Mark] = []
        var top = edge
        var cursor = 0
        func pixels(_ x: Double) -> Int { max(1, Int(x.rounded())) }
        func mark(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ ink: Paper) {
            marks.append(Mark(x: edge + x, y: top + y, width: w, height: h, ink: ink))
        }
        while cursor < count {
            let remaining = count - cursor
            let n: Int = switch mode {
            case .focus: min(remaining, remaining == 4 ? 4 : 3)
            case .cover: cursor == 0 ? 1 : min(remaining, remaining == 4 ? 2 : 3)
            case .offset: min(remaining, 2)
            default: min(remaining, remaining == 4 ? 2 : columns)
            }
            let indices = cursor..<(cursor + n)
            var tiles: [Tile] = []
            var bandHeight = 0
            func tile(_ index: Int, x: Int, y: Int, w: Int, h: Int) {
                tiles.append(Tile(index: index, x: edge + x, y: top + y, size: Pixels(width: w, height: h)))
                bandHeight = max(bandHeight, y + h)
            }
            if mode == .focus && n > 1 {
                // Balance a feature image against a stack with the same total height.
                let stack = (cursor + 1)..<(cursor + n)
                let fraction = n == 2 ? 0.72 : 1.0
                let sum = stack.reduce(0.0) { $0 + 1 / ratios[$1] }
                let seams = (n - 2) * space
                let ratio = ratios[cursor]
                let ideal = (Double(bodyWidth - space) * fraction - Double(seams) * ratio) / (ratio * sum + fraction)
                let right = min(bodyWidth - space - 1, pixels(ideal))
                let left = bodyWidth - space - right
                let heights = stack.map { pixels(Double(right) / ratios[$0]) }
                let sideHeight = heights.reduce(0, +) + seams
                let heroHeight = pixels(Double(left) / ratio)
                let reverse = sections.count % 2 != 0
                tile(cursor, x: reverse ? right + space : 0, y: max(0, (sideHeight - heroHeight) / 2),
                     w: left, h: heroHeight)
                var y = max(0, (heroHeight - sideHeight) / 2)
                for i in stack {
                    let h = heights[i - cursor - 1]
                    tile(i, x: reverse ? 0 : left + space, y: y, w: right, h: h)
                    y += h + space
                }
            } else if mode == .print {
                // A wide lower margin gives each photograph a physical print border.
                let slot = (bodyWidth - (columns - 1) * space) / columns
                let inset = max(2, slot / 23)
                let imageWidth = slot - 2 * inset
                let heights = indices.map { pixels(Double(imageWidth) / ratios[$0]) }
                let tallest = heights.max()!
                let start = (bodyWidth - n * slot - (n - 1) * space) / 2
                for (j, i) in indices.enumerated() {
                    let x = start + j * (slot + space)
                    let y = (tallest - heights[j]) / 2
                    mark(x, y, slot, heights[j] + inset * 4, .white)
                    tile(i, x: x + inset, y: y + inset, w: imageWidth, h: heights[j])
                }
                bandHeight = tallest + inset * 4
            } else {
                let film = mode == .film
                let stepped = mode == .offset
                let side = film ? unit : 0
                let available = bodyWidth - 2 * side - (n - 1) * space
                let narrow = n == 1 && cursor > 0 && (mode == .cover || stepped)
                let span = narrow ? available * 3 / 4 : available
                let sum = indices.reduce(0.0) { $0 + ratios[$1] }
                let imageHeight = pixels(Double(span) / sum)
                let lift = stepped && n > 1 ? max(1, imageHeight / 5) : 0
                let rail = film ? max(5, unit * 2) : 0
                var taken = 0
                var weight = 0.0
                for (j, i) in indices.enumerated() {
                    weight += ratios[i]
                    let end = min(span - (n-j-1), max(taken + 1, pixels(Double(span) * weight / sum)))
                    let x = side + (available - span) / 2 + taken + j * space
                    let y = rail + (j == sections.count % 2 ? 0 : lift)
                    tile(i, x: x, y: y, w: end - taken, h: imageHeight)
                    taken = end
                }
                if film {
                    bandHeight = 2 * rail + imageHeight
                    mark(0, 0, bodyWidth, bandHeight, .black)
                    let holes = 10 * n
                    let pitch = bodyWidth / holes
                    let holeW = max(2, pitch / 2)
                    let holeH = max(2, rail / 3)
                    for i in 0..<holes {
                        let x = (bodyWidth - pitch * holes) / 2 + pitch * i + (pitch - holeW) / 2
                        for y in [(rail - holeH) / 2, bandHeight - (rail + holeH) / 2] {
                            mark(x, y, holeW, holeH, .sand)
                        }
                    }
                }
            }
            sections.append(Band(start: top, height: bandHeight, tiles: tiles))
            cursor += n
            top += bandHeight
            if cursor < count { top += mode == .film ? gap : space }
        }
        return Self(size: Pixels(width: fullWidth, height: top + edge), bands: sections, marks: marks)
    }
}
