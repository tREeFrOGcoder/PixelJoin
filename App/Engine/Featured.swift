import Foundation

extension CanvasPlan {
    private struct Column {
        var indices: [Int]
        var fraction: Double = 1
        var center: Double = 0.5
        var offset: Double = 0
        init(_ index: Int, offset: Double = 0) {
            indices = [index]
            self.offset = offset
        }
        init(stack: [Int], fraction: Double = 1, center: Double = 0.5) {
            indices = stack
            self.fraction = fraction
            self.center = center
        }
    }

    // Each group names its lead slots first. The input order does not change when switching styles.
    private static func groups(_ mode: Arrangement, count: Int) -> [[Column]] {
        var rows: [[Column]] = []
        var cursor = 0
        while cursor < count {
            let left = count - cursor
            let limit: Int = switch mode {
            case .triple: 6
            case .steps: 3
            case .wall: rows.count.isMultiple(of: 2) ? 2 : 3
            default: 5
            }
            // Do not strand a single picture in a last row.
            let n = left == limit + 1 && limit > 2 ? limit - 1 : min(left, limit)
            let ids = Array(cursor..<(cursor + n))
            cursor += n
            func row(_ ids: [Int]) -> [Column] { ids.map { Column($0) } }
            guard n > 1 else { rows.append(row(ids)); continue }
            switch mode {
            case .wings, .triple:
                let leads = mode == .triple ? min(3, n) : 2
                var group = row(Array(ids.prefix(leads)))
                let details = Array(ids.dropFirst(leads))
                if !details.isEmpty {
                    group.insert(Column(stack: details, fraction: details.count == 1 ? 0.62 : 1), at: leads - 1)
                }
                rows.append(group)
            case .spread:
                rows.append([Column(ids[0])])
                if n > 2 { rows.append(row(Array(ids.dropFirst(2)))) }
                rows.append([Column(ids[1])])
            case .diagonal:
                if n == 2 {
                    rows.append([Column(ids[0]), Column(ids[1], offset: 0.28)])
                } else if n == 3 {
                    rows.append([Column(ids[0]), Column(stack: [ids[2]], fraction: 0.56), Column(ids[1])])
                } else {
                    rows.append([Column(ids[0]), Column(stack: [ids[2]], fraction: 0.64, center: 1)])
                    rows.append([Column(stack: Array(ids.dropFirst(3)), fraction: n == 4 ? 0.64 : 1, center: 0),
                                 Column(ids[1])])
                }
            case .steps:
                let descending = rows.count.isMultiple(of: 2)
                rows.append(ids.enumerated().map { j, index in
                    Column(index, offset: Double(descending ? j : n - j - 1) * 0.18)
                })
            default: rows.append(row(ids))
            }
        }
        return rows
    }

    static func featured(_ sizes: [Pixels], _ options: Options, width: Int) -> Self {
        let mode = options.arrangement
        let rows = groups(mode, count: sizes.count)
        let gap = options.spacing, edge = options.margin
        let columnCount = rows.map(\.count).max() ?? 1
        let scale: Double = switch mode {
        case .spread: 1
        case .wings: 2.5
        case .triple: 3.4
        case .diagonal: 1.7
        default: Double(columnCount)
        }
        let span = max(12, Int((Double(width) * min(Double(columnCount), scale)).rounded()))
            + (columnCount - 1) * gap
        let aspect = sizes.map { Double($0.height) / Double($0.width) }
        var bands: [Band] = []
        var y = edge
        for columns in rows {
            let available = span - (columns.count - 1) * gap
            let sums = columns.map { col in col.indices.reduce(0.0) { $0 + aspect[$1] } }
            let seams = columns.map { ($0.indices.count - 1) * gap }
            // Column width = (shared height * fraction - vertical gutters) / sum(height / width).
            var numerator = Double(available), denominator = 0.0
            for i in columns.indices {
                numerator += Double(seams[i]) / sums[i]
                denominator += columns[i].fraction / sums[i]
            }
            let ideal = numerator / denominator
            let widths = divide(available, weights: columns.indices.map {
                max(1, (ideal * columns[$0].fraction - Double(seams[$0])) / sums[$0])
            })
            var x = edge, bandHeight = 0
            var tiles: [Tile] = []
            for (index, col) in columns.enumerated() {
                let h = max(col.indices.count + seams[index], Int((ideal * col.fraction).rounded()))
                let dy = max(0, Int(((ideal - Double(h)) * col.center + col.offset * ideal).rounded()))
                let heights = divide(h - seams[index], weights: col.indices.map { aspect[$0] })
                var top = y + dy
                for (j, input) in col.indices.enumerated() {
                    let size = Pixels(width: widths[index], height: heights[j])
                    tiles.append(Tile(index: input, x: x, y: top, size: size))
                    top += heights[j] + gap
                }
                bandHeight = max(bandHeight, dy + h)
                x += widths[index] + gap
            }
            bands.append(Band(start: y, height: bandHeight, tiles: tiles))
            y += bandHeight + gap
        }
        return Self(size: Pixels(width: span + 2 * edge, height: y - gap + edge), bands: bands)
    }
}
