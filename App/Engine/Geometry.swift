import Foundation

enum JoinError: LocalizedError {
    case raw, heic, unreadable, oversizedInput, oversizedOutput, write, access, count

    var errorDescription: String? {
        switch self {
        case .raw: "系统无法完整解码此 RAW。请先用相机或修图软件导出高质量 JPEG 或 PNG 后重试。"
        case .heic: "当前设备无法生成此尺寸的 HEIC。可改选 JPEG、PNG 或减小最长边。"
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

enum Arrangement: String, CaseIterable, Codable, Sendable {
    case down = "竖拼", across = "横拼", grid = "网格"
    case focus = "主次", cover = "画报", offset = "错落", film = "胶片", print = "相纸"

    case wings = "双翼", spread = "双封", triple = "三联", diagonal = "对角"
    case steps = "阶梯", wall = "拼墙"

    case editorial = "杂志封面", instant = "蓝调手账", postage = "海岛邮局", cinema = "宽银幕"
    case orbit = "星轨", arch = "日光拱廊", slash = "斜切", garden = "剪纸花园"

    case canvas = "画布"
    case smart = "自适应", leadPhoto = "大主图", doubleColumn = "双栏长图"

    static let adaptive: [Self] = [.smart, .leadPhoto, .doubleColumn]
    static let posters: [Self] = [.editorial, .instant, .postage, .cinema, .orbit, .arch, .slash, .garden]
    var isPoster: Bool { Self.posters.contains(self) }
    static let featured: [Self] = [.wings, .spread, .triple, .diagonal, .steps, .wall]
    static let basic: [Self] = [.down, .across, .grid]
    var creative: Bool { !Self.basic.contains(self) }
}
enum Sizing: String, CaseIterable, Codable, Sendable {
    case aligned = "高清对齐", original = "原尺寸"
}
enum Placement: String, CaseIterable, Codable, Sendable {
    case start = "靠前", center = "居中", end = "靠后"
    func inset(_ delta: Int) -> Int {
        switch self { case .start: 0; case .center: delta / 2; case .end: delta }
    }
}
enum Paper: String, CaseIterable, Codable, Sendable {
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
struct Options: Equatable, Codable, Sendable {
    var arrangement = Arrangement.down
    var columns = 2
    var placement = Placement.center
    var gap = 0
    var linked = false
    var outer = 0
    var paper = Paper.auto
    var sizing = Sizing.aligned
    var encoding = Encoding()
    var ratio: PosterRatio?
    var wholePhotos: Bool?
    var lettering: Bool?
    var composition: PhotoComposition?
    var board: Board?
    var gapStyle: GapStyle?
    var autoColumns: Bool?
    var gridWhole: Bool?

    func gridColumns(count: Int) -> Int {
        let proposed = autoColumns == true ? Int(ceil(sqrt(Double(max(0, count))))) : columns
        return max(1, min(8, count, proposed))
    }

    var spacing: Int { gapStyle == nil ? min(256, max(0, gap)) : max(0, gap) }
    var margin: Int { linked ? spacing : min(256, max(0, outer)) }

    mutating func linkSpacing() {
        outer = margin
        linked.toggle()
    }

    mutating func setSpacing(_ value: Int, outside: Bool) {
        let pixels = min(256, max(0, value))
        if outside && !linked { outer = pixels } else { gap = pixels }
    }
    var aligned: Bool { sizing == .aligned || arrangement.creative }
    var background: Paper {
        encoding.lossy && chosenPaper == .clear ? .white : chosenPaper
    }
    var chosenPaper: Paper {
        if paper != .auto { return paper }
        switch arrangement {
        case .film: return .black
        case .print: return .sand
        case .offset, .steps: return .sage
        case .canvas, .smart, .leadPhoto, .doubleColumn, .focus, .cover, .wings, .spread, .triple, .diagonal, .wall: return .white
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
        var crop: Framing?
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
    var poster: Poster?
    var gap = 0
    var margin = 0
    var limited = false
    var encoding = Encoding()
    var tiles: [Tile] { bands.flatMap(\.tiles) }
    var fits: Bool {
        size.width <= encoding.maxEdge && size.height <= encoding.maxEdge && size.width * size.height <= (poster == nil ? encoding.maxPixels : min(36_000_000, encoding.maxPixels))
            && bands.allSatisfy { band in band.tiles.allSatisfy {
                $0.size.width <= 65_535 && $0.size.height <= 65_535 &&
                $0.size.width * $0.size.height <= 64_000_000
            } }
    }

    init(_ sizes: [Pixels], _ options: Options) throws {
        // Measure the exported short edge after fitting and codec caps. A seam
        // itself may change the canvas, so refine to integer-pixel convergence.
        var resolved = options
        if let style = options.gapStyle {
            resolved.gap = 0
            for _ in 0..<6 {
                let probe = try Self(sizes, resolved: resolved)
                let next = style.pixels(for: probe.size)
                if next == resolved.gap { self = probe; return }
                resolved.gap = next
            }
        }
        try self.init(sizes, resolved: resolved)
    }

    private init(_ sizes: [Pixels], resolved options: Options) throws {
        guard (1...Self.limit).contains(sizes.count) else { throw JoinError.count }
        try sizes.forEach { try $0.validate() }
        let w = sizes.map(\.width).max()!, h = sizes.map(\.height).max()!
        let reference = max(w, h)
        // Solve once. Pixel-limit search must not repeatedly select a different layout.
        let mode = options.arrangement
        let board = mode == .canvas
            ? (options.board?.checked(for: sizes) ?? Board(sizes: sizes, ratio: Board.suggested(sizes))) : nil
        let grid = mode == .grid && options.aligned ? Self.gridCell(sizes, width: w, height: h) : nil
        let adaptive = Arrangement.adaptive.contains(mode)
        let photoLayout = adaptive ? PhotoLayout.choose(sizes, mode: mode, target: nil, gap: Double(options.spacing)) : nil
        let design = mode.isPoster && sizes.count >= 6 ? PhotoDesign(sizes, options) : nil
        func layout(_ side: Int) -> Self {
            var plan = position(side)
            plan.encoding = options.encoding
            plan.gap = options.spacing
            plan.margin = options.margin
            return plan
        }
        func position(_ side: Int) -> Self {
            let factor = Double(side) / Double(reference)
            if let board { return board.plan(sizes, options, scale: factor) }
            if let grid {
                let cell = Pixels(width: max(1, Int((Double(grid.width) * factor).rounded())),
                                  height: max(1, Int((Double(grid.height) * factor).rounded())))
                return Self.regular(sizes, options, gridCell: cell)
            }
            let width = max(1, Int((Double(w) * factor).rounded()))
            let height = max(1, Int((Double(h) * factor).rounded()))
            if let photoLayout { return photoLayout.plan(options, sizes: sizes, side: side) }
            if options.arrangement.isPoster {
                return Poster.plan(options, count: sizes.count, side: side, design: design)
            }
            if Arrangement.featured.contains(options.arrangement) {
                return Self.featured(sizes, options, width: width)
            }
            if options.arrangement.creative {
                return Self.creative(sizes, options, width: width, height: height)
            }
            let scaled = sizes.map { source -> Pixels in
                guard options.aligned else {
                    return Pixels(width: max(1, Int((Double(source.width) * factor).rounded())),
                                  height: max(1, Int((Double(source.height) * factor).rounded())))
                }
                let scale = mode == .down ? Double(width) / Double(source.width)
                                          : Double(height) / Double(source.height)
                return Pixels(width: max(1, Int((Double(source.width) * scale).rounded())),
                              height: max(1, Int((Double(source.height) * scale).rounded())))
            }
            return Self.regular(scaled, options)
        }
        var best = layout(reference)
        // A lossy preset can cap the final long edge. Original-size PNG always stays 1:1.
        if (options.aligned || options.encoding.lossy) && !best.fits {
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

    /// A single frame shape for all photos. The geometric midpoint balances
    /// the crop at both ends of the aspect range. For larger sets, use the
    /// central half of the range so a lone panorama cannot reshape every tile.
    private static func gridCell(_ sizes: [Pixels], width: Int, height: Int) -> Pixels {
        let aspects = sizes.map { Double($0.width) / Double($0.height) }.sorted()
        let trim = (aspects.count - 1) / 4
        let aspect = sqrt(aspects[trim] * aspects[aspects.count - 1 - trim])
        // Keep the largest source dimensions when the difference is rounding.
        if abs(Double(width) - Double(height) * aspect) <= 1 {
            return Pixels(width: width, height: height)
        }
        return Pixels(width: max(1, min(width, Int((Double(height) * aspect).rounded()))),
                      height: max(1, min(height, Int((Double(width) / aspect).rounded()))))
    }

    private static func regular(_ sizes: [Pixels], _ options: Options, gridCell: Pixels? = nil) -> Self {
        let columns: Int = switch options.arrangement {
        case .across: sizes.count
        case .down: 1
        default: options.gridColumns(count: sizes.count)
        }
        let rows = (sizes.count + columns - 1) / columns
        var widths = Array(repeating: gridCell?.width ?? 0, count: columns)
        var heights = Array(repeating: gridCell?.height ?? 0, count: rows)
        if gridCell == nil {
            for (i, s) in sizes.enumerated() {
                widths[i % columns] = max(widths[i % columns], s.width)
                heights[i / columns] = max(heights[i / columns], s.height)
            }
        }
        let gap = options.spacing
        let edge = options.margin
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
                let source = sizes[index]
                let s = gridCell ?? source
                var crop: Framing?
                if gridCell != nil && source.width * s.height != source.height * s.width {
                    let anchor: Double = switch options.placement {
                    case .start: 0
                    case .center: 0.5
                    case .end: 1
                    }
                    crop = options.gridWhole == true ? Framing(whole: true) : Framing(x: anchor, y: anchor)
                }
                tiles.append(Tile(index: index, x: x + options.placement.inset(widths[column] - s.width),
                                  y: y + options.placement.inset(heights[row] - s.height), size: s, crop: crop))
                x += widths[column] + gap
            }
            result.append(Band(start: y, height: heights[row], tiles: tiles))
            y += heights[row] + gap
        }
        return Self(size: size, bands: result)
    }
}
