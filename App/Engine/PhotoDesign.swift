import Foundation

enum PhotoComposition: String, Codable, CaseIterable, Sendable {
    case balanced = "均衡", focus = "主图", double = "双栏"
}

extension Arrangement {
    var preferredComposition: PhotoComposition {
        self == .editorial || self == .cinema ? .focus : .balanced
    }
}

/// Dense posters keep the style in the frame and the narrow header. The photos
/// determine the internal divisions and, by default, the height of the page.
struct PhotoDesign {
    let height: CGFloat
    let slots: [Poster.Slot]

    init(_ sizes: [Pixels], _ options: Options) {
        let mode = options.arrangement
        let side: CGFloat = mode == .cinema ? 26 : mode == .postage ? 22 : 14
        let footer: CGFloat = mode == .editorial && options.lettering != false ? 36 : 16
        let header: CGFloat = switch mode {
        case .editorial: 90
        case .instant: 74
        case .garden, .postage, .slash, .orbit: 65
        default: 50
        }
        let top = options.lettering == false ? 14 : header
        let width = 1000 - side*2
        let composition = options.composition ?? mode.preferredComposition
        let ratio = composition == .double ? nil : options.ratio
        let target = ratio.map { Double(($0.height-top-footer)/width) }
        let pattern: Arrangement = switch composition {
        case .balanced: .smart
        case .focus: .leadPhoto
        case .double: .doubleColumn
        }
        let layout = PhotoLayout.choose(sizes, mode: pattern, target: target, tallLead: mode == .cinema)
        let natural = CGFloat(layout.height(at: width))
        let total = ratio?.height ?? min(15000, max(590, natural + top + footer))
        height = total
        let scale = (total - top - footer)/natural
        let frames = layout.frames(count: sizes.count, width: width, gap: 0)
        let minimum: CGFloat = options.wholePhotos == true ? 1 : (options.wholePhotos == nil ? 0.94 : 0)
        slots = frames.enumerated().map { index, frame in
            let original = frame.width/frame.height
            var box = CGRect(x: side+frame.minX, y: top+frame.minY*scale, width: frame.width, height: frame.height*scale)
            let padding: CGFloat = mode == .instant ? 0.038 : mode == .postage ? 0.037 : 0.013
            let inset = min(box.width, box.height)*padding
            box = box.insetBy(dx: inset, dy: inset)
            if minimum > 0 {
                let w = min(box.width, box.height * original/minimum)
                let h = min(box.height, box.width / (original*minimum))
                box = CGRect(x: box.midX-w/2, y: box.midY-h/2, width: w, height: h)
            }
            if options.wholePhotos == true { return .init(rect: box, mask: .plain, angle: 0) }
            let mask: Poster.Mask = switch mode {
            case .orbit: .porthole
            case .arch: .arc
            case .slash: .diagonal
            case .garden: index.isMultiple(of: 3) ? .soft : .petal
            default: .plain
            }
            let angle = mode == .instant ? [-2.5,1.6,-1.4,2.3][index%4] * .pi/180 : 0
            return .init(rect: box, mask: mask, angle: angle)
        }
    }
}
