import Foundation

enum JoinError: LocalizedError {
    case unreadable, oversizedInput, oversizedOutput, write, access, count

    var errorDescription: String? {
        switch self {
        case .unreadable: "无法解码这张图片。请确认原图可用，或从「文件」导入静态图片。"
        case .oversizedInput: "单张图片最大支持 6,400 万像素，边长不超过 65,535 像素。"
        case .oversizedOutput: "画布超出 2.56 亿像素或单边 131,072 像素。请减少张数或调整布局。"
        case .write: "无法写入完整图片，请检查可用空间后重试。"
        case .access: "没有添加照片的权限。仍可存到「文件」，或在系统设置中允许添加照片。"
        case .count: "一次可以拼接 1 至 30 张静态图片。"
        }
    }
}

struct Pixels: Equatable, Sendable {
    let width: Int
    let height: Int
    var label: String { "\(width) × \(height)" }

    func validate() throws {
        guard width > 0 && height > 0 else { throw JoinError.unreadable }
        guard width <= 65_535, height <= 65_535, width * height <= 64_000_000 else {
            throw JoinError.oversizedInput
        }
    }
}

enum Arrangement: String, CaseIterable, Sendable {
    case down = "竖拼", across = "横拼", grid = "网格"
    case focus = "主次", cover = "画报", offset = "错落", film = "胶片", print = "相纸"

    static let basic: [Self] = [.down, .across, .grid]
    var creative: Bool { !Self.basic.contains(self) }
}
enum Sizing: String, CaseIterable, Sendable {
    case aligned = "高清对齐", original = "原尺寸"
}
enum Placement: String, CaseIterable, Sendable {
    case start = "靠前", center = "居中", end = "靠后"
    func inset(_ delta: Int) -> Int {
        switch self { case .start: 0; case .center: delta / 2; case .end: delta }
    }
}
enum Paper: String, CaseIterable, Sendable {
    case auto = "自动", clear = "透明", white = "白色", black = "黑色", sand = "暖沙", sage = "薄荷"

    var rgba: [UInt8] {
        switch self {
        case .clear, .auto: [0, 0, 0, 0]
        case .white: [255, 255, 255, 255]
        case .black: [0, 0, 0, 255]
        case .sand: [235, 222, 202, 255]
        case .sage: [189, 214, 204, 255]
        }
    }
}
struct Options: Equatable, Sendable {
    var arrangement = Arrangement.down
    var columns = 2
    var placement = Placement.center
    var gap = 0
    var border = false
    var paper = Paper.auto
    var sizing = Sizing.aligned
    var aligned: Bool { sizing == .aligned || arrangement.creative }
    var background: Paper {
        if paper != .auto { return paper }
        switch arrangement {
        case .film: return .black
        case .print: return .sand
        case .offset: return .sage
        case .focus, .cover: return .white
        default: return .clear
        }
    }
}

/// One layout in integer pixels drives the preview, the size readout and the encoder.
struct CanvasPlan: Sendable {
    static let limit = 30
    struct Tile: Sendable {
        let index: Int
        let x: Int, y: Int
        let size: Pixels
    }
    struct Band: Sendable {
        let start: Int
        let height: Int
        let tiles: [Tile]
    }
    struct Mark: Sendable {
        let x: Int, y: Int, width: Int, height: Int
        let ink: Paper
    }
    let size: Pixels
    let bands: [Band]
    let marks: [Mark]
    var limited = false
    var tiles: [Tile] { bands.flatMap(\.tiles) }
    var fits: Bool {
        size.width <= 131_072 && size.height <= 131_072 && size.width * size.height <= 256_000_000
            && bands.allSatisfy { band in band.tiles.allSatisfy {
                $0.size.width <= 65_535 && $0.size.height <= 65_535 &&
                $0.size.width * $0.size.height <= 64_000_000
            } }
    }

    init(_ sizes: [Pixels], _ options: Options) throws {
        guard (1...Self.limit).contains(sizes.count) else { throw JoinError.count }
        try sizes.forEach { try $0.validate() }
        let w = sizes.map(\.width).max()!, h = sizes.map(\.height).max()!
        let reference = max(w, h)
        func layout(_ side: Int) -> Self {
            let factor = Double(side) / Double(reference)
            let width = max(1, Int((Double(w) * factor).rounded()))
            let height = max(1, Int((Double(h) * factor).rounded()))
            if options.arrangement.creative {
                return Self.creative(sizes, options, width: width, height: height)
            }
            let scaled = sizes.map { source -> Pixels in
                guard options.aligned else { return source }
                let sx = Double(width) / Double(source.width), sy = Double(height) / Double(source.height)
                let scale: Double = switch options.arrangement {
                case .down: sx
                case .across: sy
                default: min(sx, sy)
                }
                return Pixels(width: max(1, Int((Double(source.width) * scale).rounded())),
                              height: max(1, Int((Double(source.height) * scale).rounded())))
            }
            return Self.regular(scaled, options, cell: Pixels(width: width, height: height))
        }
        var best = layout(reference)
        // Keep the original mode strictly 1:1. In aligned mode, find the largest safe common edge.
        if options.aligned && !best.fits {
            var low = 1, high = reference - 1
            while low <= high {
                let middle = (high + low) / 2
                let candidate = layout(middle)
                if candidate.fits {
                    best = candidate
                    best.limited = true
                    low = middle + 1
                } else {
                    high = middle - 1
                }
            }
        }
        self = best
    }

    init(size: Pixels, bands: [Band], marks: [Mark] = []) {
        self.size = size
        self.bands = bands
        self.marks = marks
    }

    private static func regular(_ sizes: [Pixels], _ options: Options, cell: Pixels) -> Self {
        let grid = options.arrangement == .grid && options.aligned
        let columns: Int = switch options.arrangement {
        case .across: sizes.count
        case .down: 1
        default: min(sizes.count, max(1, options.columns))
        }
        let rows = (sizes.count + columns - 1) / columns
        var widths = Array(repeating: grid ? cell.width : 0, count: columns)
        var heights = Array(repeating: grid ? cell.height : 0, count: rows)
        for (i, s) in sizes.enumerated() {
            widths[i % columns] = max(widths[i % columns], s.width)
            heights[i / columns] = max(heights[i / columns], s.height)
        }
        let gap = min(256, max(0, options.gap))
        let edge = options.border ? gap : 0
        let size = Pixels(width: widths.reduce(0, +) + gap * (columns - 1) + 2 * edge,
                          height: heights.reduce(0, +) + gap * (rows - 1) + 2 * edge)
        var result: [Band] = []
        var y = edge
        for row in 0..<rows {
            var tiles: [Tile] = []
            var x = edge
            for column in 0..<columns {
                let index = row * columns + column
                guard index < sizes.count else { break }
                let s = sizes[index]
                tiles.append(Tile(index: index, x: x + options.placement.inset(widths[column] - s.width),
                                  y: y + options.placement.inset(heights[row] - s.height), size: s))
                x += widths[column] + gap
            }
            result.append(Band(start: y, height: heights[row], tiles: tiles))
            y += heights[row] + gap
        }
        return Self(size: size, bands: result)
    }
}
