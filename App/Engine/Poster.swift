import CoreGraphics
import Foundation

enum PosterRatio: String, Codable, CaseIterable, Sendable {
    case portrait = "4:5", square = "1:1", story = "9:16"
    var height: CGFloat {
        switch self { case .portrait: 1250; case .square: 1000; case .story: 16000/9 }
    }
}

/// Design in a 1000-unit coordinate space. The preview, hit targets and final render share paths.
struct Poster: Sendable {
    enum Mask: Sendable { case plain, circle, arch, bowl, leaf, slant, soft, porthole, arc, diagonal, petal }
    struct Slot: Sendable {
        let rect: CGRect
        let mask: Mask
        let angle: CGFloat
        var rotation: CGAffineTransform {
            CGAffineTransform(translationX: rect.midX, y: rect.midY).rotated(by: angle)
                .translatedBy(x: -rect.midX, y: -rect.midY)
        }
        var path: CGPath {
            let r = rect, radius = min(r.width, r.height) * 0.5
            switch mask {
            case .plain: return CGPath(rect: r, transform: nil)
            case .circle: return CGPath(ellipseIn: r, transform: nil)
            case .soft: return CGPath(roundedRect: r, cornerWidth: radius*0.2, cornerHeight: radius*0.2, transform: nil)
            case .porthole:
                return CGPath(roundedRect: r, cornerWidth: radius*0.56, cornerHeight: radius*0.56, transform: nil)
            case .petal:
                let p = CGMutablePath()
                let bend = radius*0.72
                p.move(to: CGPoint(x: r.minX, y: r.maxY))
                p.addLine(to: CGPoint(x: r.minX, y: r.minY + bend))
                p.addQuadCurve(to: CGPoint(x: r.minX+bend, y: r.minY), control: r.origin)
                p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
                p.addLine(to: CGPoint(x: r.maxX, y: r.maxY-bend))
                p.addQuadCurve(to: CGPoint(x: r.maxX-bend, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
                p.closeSubpath()
                return p
            case .arch, .bowl, .arc:
                let arc = mask == .arc ? radius*0.39 : min(r.width * 0.5, r.height * 0.78)
                let p = CGMutablePath()
                p.move(to: CGPoint(x: r.minX, y: r.maxY))
                p.addLine(to: CGPoint(x: r.minX, y: r.minY + arc))
                p.addCurve(to: CGPoint(x: r.midX, y: r.minY),
                           control1: CGPoint(x: r.minX, y: r.minY + arc * 0.448),
                           control2: CGPoint(x: r.midX - r.width * 0.276, y: r.minY))
                p.addCurve(to: CGPoint(x: r.maxX, y: r.minY + arc),
                           control1: CGPoint(x: r.midX + r.width * 0.276, y: r.minY),
                           control2: CGPoint(x: r.maxX, y: r.minY + arc * 0.448))
                p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
                p.closeSubpath()
                if mask != .bowl { return p }
                var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: 2*r.midY)
                return p.copy(using: &flip)!
            case .leaf:
                let p = CGMutablePath()
                p.move(to: CGPoint(x: r.minX, y: r.maxY))
                p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
                p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
                p.closeSubpath()
                return p
            case .slant, .diagonal:
                let p = CGMutablePath()
                let d = mask == .diagonal ? radius*0.13 : min(110, r.width * 0.26)
                p.addLines(between: [CGPoint(x: r.minX + d, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                                     CGPoint(x: r.maxX - d, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)])
                p.closeSubpath()
                return p
            }
        }
    }

    let mode: Arrangement
    let height: CGFloat
    let scale: CGFloat
    let edge: CGFloat
    let full: Bool
    let type: Bool
    let paper: Paper
    let slots: [Slot]

    var dense: Bool { slots.count >= 6 }

    static func plan(_ options: Options, count: Int, side: Int, design: PhotoDesign?) -> CanvasPlan {
        let mode = options.arrangement
        let height = design?.height ?? (options.ratio ?? .portrait).height
        let width = max(320, Int((CGFloat(side) * min(2.2, sqrt(CGFloat(count) * 0.72))).rounded()))
        let scale = CGFloat(width) / 1000
        let body = Int((height * scale).rounded())
        let edge = options.margin
        var slots = design?.slots ?? layout(mode, count, height, titles: options.lettering != false)
        if options.wholePhotos == true && design == nil {
            slots = slots.map {
                let extra = mode == .slash ? min(110, $0.rect.width * 0.26)/2 : 0
                let inset = mode == .instant ? min($0.rect.width,$0.rect.height)*0.06 : 0
                return Slot(rect: $0.rect.insetBy(dx: extra+inset, dy: inset), mask: .plain, angle: 0)
            }
        }
        let tiles = slots.enumerated().map { i, slot -> CanvasPlan.Tile in
            let r = slot.rect
            return .init(index: i, x: edge + Int((r.minX * scale).rounded()), y: edge + Int((r.minY * scale).rounded()),
                         size: Pixels(width: max(1, Int((r.width * scale).rounded())),
                                      height: max(1, Int((r.height * scale).rounded()))))
        }
        var plan = CanvasPlan(size: Pixels(width: width + edge*2, height: body + edge*2),
                              bands: [.init(start: edge, height: body, tiles: tiles)])
        plan.poster = Poster(mode: mode, height: height, scale: scale, edge: CGFloat(edge),
                             full: options.wholePhotos == true, type: options.lettering != false,
                             paper: options.paper, slots: slots)
        return plan
    }

    private static func layout(_ mode: Arrangement, _ n: Int, _ h: CGFloat, titles: Bool) -> [Slot] {
        var slots: [Slot] = []
        func add(_ rect: CGRect, _ mask: Mask = .plain, _ tilt: CGFloat = 0) {
            slots.append(Slot(rect: rect, mask: mask, angle: tilt * .pi / 180))
        }
        // Distribute the remainder through the middle. No sparse last row.
        func grid(_ rect: CGRect, count: Int, rows: Int, gap: CGFloat, cell: (CGRect, Int, Int) -> Void) {
            let r = min(count, max(rows, 1))
            guard r > 0 else { return }
            let rh = (rect.height - CGFloat(r-1)*gap) / CGFloat(r)
            var used = 0
            for row in 0..<r {
                let cols = ((row+1)*count + r/2)/r - used
                let cw = (rect.width - CGFloat(cols-1)*gap) / CGFloat(cols)
                for col in 0..<cols {
                    cell(CGRect(x: rect.minX + CGFloat(col)*(cw+gap), y: rect.minY + CGFloat(row)*(rh+gap),
                                width: cw, height: rh), col, cols)
                }
                used += cols
            }
        }
        let rows = max(1, Int(sqrt(CGFloat(n) * h/1100).rounded()))
        switch mode {
        case .editorial:
            let top: CGFloat = titles ? 190 : 44
            let available = h - top - (titles ? 74 : 44)
            let leads = n < 4 ? n : 3
            let remaining = n-leads
            let lines = (remaining+3)/4
            let main = remaining > 0 ? available * max(0.29, 1 / (1 + CGFloat(lines)*0.52)) : available
            let w: CGFloat = leads == 1 ? 912 : leads == 2 ? 516 : 570
            add(CGRect(x: 44, y: top, width: w, height: main))
            grid(CGRect(x: w+58, y: top, width: 898-w, height: main),
                 count: leads-1, rows: 2, gap: 14) { r,_,_ in add(r) }
            if remaining > 0 {
                grid(CGRect(x: 44, y: top+main+14, width: 912, height: available-main-14),
                     count: remaining, rows: lines, gap: 14) { r,_,_ in add(r) }
            }
        case .instant:
            let tilts: [CGFloat] = [-8, 5, 6, -5, -3, 9, -6]
            let top: CGFloat = titles ? 150 : 62
            grid(CGRect(x: 60, y: top, width: 880, height: h-top-61),
                 count: n, rows: rows, gap: 0) { r,col,cols in
                let d = min(r.width, r.height)
                let maxWidth = min(r.width * 0.98, r.height * 1.42)
                let maxHeight = min(r.height * 0.89, maxWidth * 1.35)
                let y = r.midY - maxHeight/2 + (cols == 1 ? 0 : (col % 2 == 0 ? -0.043 : 0.022))*d
                add(CGRect(x: r.midX-maxWidth/2, y: y, width: maxWidth, height: maxHeight),
                    .plain, tilts[slots.count % tilts.count])
            }
        case .postage:
            let top: CGFloat = titles ? 156 : 72
            grid(CGRect(x: 58, y: top, width: 884, height: h-top-72),
                 count: n, rows: rows, gap: 12) { r,_,_ in
                let d = min(r.width, r.height)
                add(r.insetBy(dx: d*0.087, dy: d*0.095), .plain, slots.count % 3 == 1 ? 2 : -1)
            }
        case .cinema:
            let top: CGFloat = titles ? 96 : 35
            let lines = min(n, max(1, Int(sqrt(CGFloat(n)*h/550).rounded())))
            let window = CGRect(x: 49, y: top, width: 902, height: h-top-31)
            if n > 2 && n <= 9 {
                let lower = n/2
                let main = (window.height - CGFloat(lower)*19) * 1.7 / (CGFloat(lower) + 1.7)
                add(CGRect(x: 49, y: top, width: 902, height: main))
                grid(CGRect(x: 49, y: top+main+19, width: 902, height: window.height-main-19),
                     count: n-1, rows: lower, gap: 19) { r,_,_ in add(r) }
            } else {
                grid(window, count: n, rows: lines, gap: 17) { r,_,_ in add(r) }
            }
        case .orbit:
            let region = CGRect(x: 36, y: titles ? 112 : 40, width: 928, height: h-(titles ? 160 : 80))
            if (2...5).contains(n) {
                let centers: [(CGFloat, CGFloat, CGFloat)] = switch n {
                case 2: [(0.35,0.30,0.64),(0.68,0.76,0.54)]
                case 3: [(0.34,0.32,0.65),(0.77,0.67,0.45),(0.29,0.84,0.30)]
                case 4: [(0.31,0.30,0.60),(0.80,0.23,0.35),(0.72,0.72,0.55),(0.20,0.78,0.38)]
                default: [(0.31,0.30,0.60),(0.80,0.23,0.35),(0.73,0.68,0.52),(0.18,0.78,0.33),(0.45,0.91,0.17)]
                }
                for (x,y,v) in centers {
                    let d = min(region.width, region.height)*v
                    add(CGRect(x: region.minX + region.width*x-d/2, y: region.minY+region.height*y-d/2, width: d, height: d), .circle)
                }
            } else {
                grid(region, count: n, rows: rows, gap: 12) { r,_,_ in
                    let d = min(r.width,r.height) * (slots.count % 3 == 1 ? 0.77 : 0.98)
                    add(CGRect(x: r.midX-d/2, y: r.midY-d/2, width: d, height: d), .circle)
                }
            }
        case .arch:
            let top: CGFloat = titles ? 153 : 57
            let r = n <= 3 ? 1 : max(2, Int(sqrt(CGFloat(n)*h/1950).rounded()))
            grid(CGRect(x: 44, y: top, width: 912, height: h-top-58),
                 count: n, rows: r, gap: 19) { box,col,cols in
                let extra = cols >= 3 && col % 2 == 0 ? box.height * 0.14 : 0
                add(CGRect(x: box.minX, y: box.minY+extra, width: box.width, height: box.height-extra),
                    Int(((box.minY-top)/(box.height+19)).rounded()).isMultiple(of: 2) ? .arch : .bowl)
            }
        case .slash:
            let top: CGFloat = titles ? 145 : 36
            let r = n <= 3 ? 1 : rows
            grid(CGRect(x: 46, y: top, width: 908, height: h-top-46),
                 count: n, rows: r, gap: 12) { cell,col,cols in
                let amount = min(110, cell.width*0.3)
                let expand = amount * CGFloat(cols-1)/CGFloat(cols)
                add(CGRect(x: cell.minX-expand/2 + (CGFloat(cols-1)/2-CGFloat(col))*amount/CGFloat(cols),
                           y: cell.minY, width: cell.width+expand, height: cell.height), .slant)
            }
        default:
            let masks: [Mask] = [.soft,.leaf,.bowl,.arch,.soft,.leaf,.soft,.arch]
            let top: CGFloat = titles ? 154 : 42
            grid(CGRect(x: 36, y: top, width: 928, height: h-top-40), count: n, rows: rows,
                 gap: 15) { r,_,_ in add(r, masks[slots.count % masks.count]) }
        }
        return slots
    }
}
