import CoreGraphics
import CoreText
import Foundation

extension Poster {
    /// Context starts in top-left canvas pixels. The photo provider releases each decoded frame on return.
    func paint(in c: CGContext, size: Pixels, source: (Int) throws -> (CGImage, Pixels, CGAffineTransform)) rethrows {
        c.saveGState()
        defer { c.restoreGState() }
        let art = PrintArt(c: c, poster: self)
        let page = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        c.clip(to: page)
        if paper == .auto {
            c.setFillColor(art.background)
            c.fill(page)
        }
        c.translateBy(x: edge, y: edge)
        c.scaleBy(x: scale, y: scale)
        c.clip(to: CGRect(x: 0, y: 0, width: 1000, height: height))
        c.setShouldAntialias(true)
        art.decorate()
        for (i,slot) in slots.enumerated() {
            try autoreleasepool {
                c.saveGState()
                defer { c.restoreGState() }
                c.concatenate(slot.rotation)
                let r = slot.rect
                art.mount(r, index: i)
                let (image, pixels, transform) = try source(i)
                let w = CGFloat(pixels.width), h = CGFloat(pixels.height)
                var factor = max(r.width/w, r.height/h)
                c.saveGState()
                if full {
                    factor = min(r.width/w, r.height/h)
                } else {
                    c.addPath(slot.path)
                    c.clip()
                }
                c.translateBy(x: r.midX - w*factor/2, y: r.midY + h*factor/2)
                c.scaleBy(x: factor, y: -factor)
                c.concatenate(transform)
                c.interpolationQuality = .high
                c.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                c.restoreGState()
                art.finish(r, index: i)
            }
        }
        art.overprint()
    }
}

private func ink(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

/// Vector ornaments, paper, type and registration marks are drawn at the chosen output resolution.
private struct PrintArt {
    let c: CGContext
    let poster: Poster
    private var h: CGFloat { poster.height }
    private var caption: Bool { poster.type }
    private var count: String { String(format: "%02d", poster.slots.count) }
    private var dark: Bool {
        poster.paper == .black || (poster.paper == .auto && [.instant, .orbit, .cinema].contains(poster.mode))
    }
    private var pen: CGColor { dark ? ink(0xfff8e8) : ink(0x192327) }
    private var accent: CGColor { dark ? ink(0xffca69) : ink(0xcf492b) }
    var background: CGColor {
        switch poster.mode {
        case .instant: ink(0x244780)
        case .postage: ink(0xb9d7cc)
        case .cinema: ink(0x111111)
        case .orbit: ink(0x131d3b)
        case .arch: ink(0xffe6c6)
        case .slash: ink(0xe3fb49)
        case .garden: ink(0xffcaca)
        default: ink(0xf9f7ef)
        }
    }

    private func line(_ x: CGFloat, _ y: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ color: CGColor, _ width: CGFloat) {
        c.setStrokeColor(color)
        c.setLineWidth(width)
        c.move(to: CGPoint(x: x, y: y))
        c.addLine(to: CGPoint(x: x2, y: y2))
        c.strokePath()
    }

    private func label(_ text: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat,
                       _ color: CGColor, font: String = "Menlo-Bold", anchor: CGFloat = 0) {
        let style = [kCTFontAttributeName: CTFontCreateWithName(font as CFString, size, nil),
                     kCTForegroundColorAttributeName: color] as CFDictionary
        guard let string = CFAttributedStringCreate(nil, text as CFString, style) else { return }
        let line = CTLineCreateWithAttributedString(string)
        let width = CTLineGetTypographicBounds(line, nil, nil, nil)
        c.saveGState()
        c.translateBy(x: x - width*anchor, y: y)
        c.scaleBy(x: 1, y: -1)
        c.textMatrix = .identity
        c.textPosition = .zero
        CTLineDraw(line, c)
        c.restoreGState()
    }

    private func star(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ color: CGColor,
                      rays: Int = 4, inner: CGFloat = 0.24) {
        let path = CGMutablePath()
        for i in 0..<(rays*2) {
            let a = CGFloat(i) * .pi / CGFloat(rays)
            let d = i % 2 == 0 ? radius : radius*inner
            let p = CGPoint(x: x + d*cos(a), y: y + d*sin(a))
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        c.setFillColor(color)
        c.addPath(path)
        c.fillPath()
    }

    private func compactArt() {
        switch poster.mode {
        case .editorial:
            if caption {
                label("Vista", 14, 72, 80, pen, font: "TimesNewRomanPS-BoldMT")
                star(197,30,15,accent,rays: 12,inner: 0.6)
                label("THE PHOTO ISSUE    /    N° \(count)",980,61,21,pen,anchor: 1)
                line(16,82,984,82,pen,2)
                label("VISUAL DIARY",16,h-11,16,pen)
                label("01 — \(count)",984,h-11,16,accent,anchor: 1)
            }
        case .instant:
            let grid = pen.copy(alpha: 0.16)!
            for x in stride(from: CGFloat(0), through: 1000, by: 32) { line(x,0,x,h,grid,1) }
            for y in stride(from: CGFloat(0), through: h, by: 32) { line(0,y,1000,y,grid,1) }
            if caption {
                label("Little things",23,52,54,pen,font:"SnellRoundhand-Bold")
                star(312,36,18,accent,rays: 5,inner: 0.48)
                label("S C R A P B O O K    /    \(count)",978,48,18,pen,anchor: 1)
            }
        case .postage:
            for y in stride(from: CGFloat(0), through: h-8, by: 28) {
                for x in [CGFloat(0),986] {
                    line(x,y+14,x+14,y,Int(y)%56 == 0 ? ink(0xd54b38) : ink(0x275385),10)
                }
            }
            if caption {
                label("PAR AVION",29,55,51,pen,font:"AvenirNext-Heavy")
                label("AIR MAIL   •   \(count) PCS",970,47,21,pen,anchor: 1)
            }
        case .cinema:
            c.setFillColor(pen.copy(alpha: 0.75)!)
            for y in stride(from: CGFloat(10), through: h-20, by: 28) {
                for x in [CGFloat(7),981] {
                    c.addPath(CGPath(roundedRect: CGRect(x:x,y:y,width:12,height:17), cornerWidth:2,cornerHeight:2,transform:nil))
                    c.fillPath()
                }
            }
            if caption {
                label("CINEMASCOPE",32,39,36,pen,font:"AvenirNextCondensed-Heavy")
                label("REEL 01   /   \(count) FRAMES",967,36,20,accent,anchor: 1)
            }
        case .orbit:
            if caption {
                label("L U N A",23,51,47,pen,font:"TimesNewRomanPSMT")
                label("PHASES   /   \(count)",977,46,19,accent,anchor: 1)
                for i in 0..<7 { star(CGFloat(405+36*i),36,i == 3 ? 17 : 6,accent) }
            }
            if !poster.full {
                for slot in poster.slots {
                    let r = slot.rect, d = min(r.width,r.height)
                    star(r.minX+d*0.043,r.minY+d*0.043,d*0.04,accent)
                    star(r.maxX-d*0.044,r.maxY-d*0.044,d*0.027,pen)
                }
            }
        case .arch:
            if caption {
                label("S  O  L  E  I  L",500,36,28,pen,font:"TimesNewRomanPS-BoldMT",anchor:0.5)
                for i in 0..<3 {
                    let y = CGFloat(i)*6+21
                    line(20,y,350,y,accent,2)
                    line(650,y,980,y,accent,2)
                }
            }
        case .slash:
            if caption {
                label("IN MOTION",17,54,55,pen,font:"HelveticaNeue-BoldItalic")
                for i in 0..<7 { let x = CGFloat(832+i*20); line(x,53,x+20,14,pen,11) }
            }
        default:
            if caption {
                label("Bloom",16,54,61,pen,font:"Georgia-BoldItalic")
                for i in 0..<3 {
                    let x = CGFloat(839+i*60)
                    star(x,34,27,[ink(0xf45735),ink(0x4650be),ink(0xffee59)][i],rays: 10,inner: 0.65)
                    c.setFillColor(ink(0x192327))
                    c.fillEllipse(in: CGRect(x:x-5,y:29,width:10,height:10))
                }
            }
        }
    }

    func decorate() {
        if poster.dense { compactArt(); return }
        switch poster.mode {
        case .editorial:
            if caption {
                label("Vista", 40, 145, 157, pen, font: "TimesNewRomanPS-BoldMT")
                star(401, 63, 28, accent, rays: 12, inner: 0.58)
                label("THE PHOTO ISSUE", 954, 78, 25, pen, anchor: 1)
                label("N° \(count)   /   VISUAL DIARY", 954, 128, 20, accent, anchor: 1)
                line(44, 169, 956, 169, pen, 4)
                line(44, h-53, 956, h-53, pen, 2)
                label("A COLLECTION OF MOMENTS", 44, h-22, 19, pen)
                label("01 — \(count)", 956, h-22, 19, pen, anchor: 1)
            }
        case .instant:
            let grid = pen.copy(alpha: 0.14)!
            for x in stride(from: CGFloat(0), through: 1000, by: 40) { line(x,0,x,h,grid,1) }
            for y in stride(from: CGFloat(0), through: h, by: 40) { line(0,y,1000,y,grid,1) }
            if caption {
                label("Little things", 53, 81, 73, pen, font: "SnellRoundhand-Bold")
                label("S C R A P B O O K    /    \(count)", 947, 70, 19, pen, anchor: 1)
            }
        case .postage:
            for y in stride(from: CGFloat(4), through: h, by: 50) {
                let color = Int(y) % 100 < 50 ? ink(0xee6045) : ink(0x296084)
                for x in [CGFloat(5), 976] { line(x,y+18,x+19,y,color,15) }
            }
            if caption {
                label("PAR AVION", 54, 100, 74, pen, font: "AvenirNext-Heavy")
                line(57,116,560,116,accent,6)
                label("AIR MAIL    /    \(count) PCS", 935, 89, 23, pen, anchor: 1)
            }
        case .cinema:
            for y in stride(from: CGFloat(17), through: h-27, by: 43) {
                for x in [CGFloat(12), 970] {
                    c.setFillColor(pen.copy(alpha: 0.75)!)
                    c.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: 18, height: 26),
                                     cornerWidth: 4, cornerHeight: 4, transform: nil))
                    c.fillPath()
                }
            }
            if caption {
                star(73,52,22,accent,rays: 8, inner: 0.46)
                label("CINEMASCOPE", 115, 65, 43, pen, font: "AvenirNextCondensed-Heavy")
                label("REEL 01    /    \(count) FRAMES", 946, 62, 22, accent, anchor: 1)
            }
        case .orbit:
            c.saveGState()
            c.translateBy(x: 500, y: h/2)
            c.rotate(by: -0.63)
            c.setStrokeColor(pen.copy(alpha: 0.55)!)
            c.setLineWidth(2)
            for y in [-36.0, 0, 36.0] {
                c.strokeEllipse(in: CGRect(x: -718, y: -h*0.28+y, width: 1436, height: h*0.56))
            }
            c.restoreGState()
            for i in 0..<109 {
                let x = CGFloat((i*283+57)%991)
                let y = CGFloat((i*i*131+11)%987)*h/987
                star(x,y,i%9 == 0 ? 13 : 3, i%2 == 0 ? pen : accent)
            }
            if caption {
                label("L U N A", 46, 81, 62, pen, font: "TimesNewRomanPSMT")
                label("PHASES   /   \(count)", 950, 70, 21, accent, anchor: 1)
            }
        case .arch:
            if caption {
                c.setFillColor(accent)
                c.fillEllipse(in: CGRect(x: 452, y: 40, width: 96, height: 96))
                for i in 0..<5 {
                    let y = CGFloat(i)*10+70
                    line(44,y,421,y,accent,3)
                    line(579,y,956,y,accent,3)
                }
                label("S  O  L  E  I  L", 500, h-20, 24, pen, font: "TimesNewRomanPS-BoldMT", anchor: 0.5)
            }
        case .slash:
            if caption {
                label("IN MOTION", 35, 111, 115, pen, font: "HelveticaNeue-BoldItalic")
                for i in 0..<5 {
                    let x = CGFloat(i)*34 + 772
                    line(x,111,x+44,32,pen,18)
                }
            }
        default:
            if caption {
                label("Bloom", 34, 115, 128, pen, font: "Georgia-BoldItalic")
                for i in 0..<3 {
                    let x = CGFloat(i)*113+674
                    star(x,78,56,[ink(0xf45735),ink(0x4650be),ink(0xfcef63)][i], rays: 10, inner: 0.62)
                    c.setFillColor(ink(0x192327))
                    c.fillEllipse(in: CGRect(x: x-12, y: 66, width: 24, height: 24))
                }
            }
        }
    }

    func mount(_ r: CGRect, index: Int) {
        let d = min(r.width, r.height)
        guard poster.mode == .postage || poster.mode == .instant else { return }
        let stamp = poster.mode == .postage
        let padding = (poster.dense ? (stamp ? 0.029 : 0.019) : (stamp ? 0.065 : 0.035)) * d
        var border = r.insetBy(dx: -padding, dy: -padding)
        if !stamp { border.size.height += d * (poster.dense ? 0.018 : 0.087) }
        c.saveGState()
        let shape = CGMutablePath()
        shape.addRect(border)
        if stamp {
            let radius = d * (poster.dense ? 0.010 : 0.014)
            let dx = border.width / (border.width / (radius*3.35)).rounded()
            let dy = border.height / (border.height / (radius*3.35)).rounded()
            for x in stride(from: border.minX+dx/2, to: border.maxX-0.01, by: dx) {
                for y in [border.minY, border.maxY] {
                    shape.addEllipse(in: CGRect(x: x-radius, y: y-radius, width: 2*radius, height: 2*radius))
                }
            }
            for y in stride(from: border.minY+dy/2, to: border.maxY-0.01, by: dy) {
                for x in [border.minX, border.maxX] {
                    shape.addEllipse(in: CGRect(x: x-radius, y: y-radius, width: 2*radius, height: 2*radius))
                }
            }
            c.clip(to: border)
        }
        c.setFillColor(ink(0xfffcef))
        if !stamp {
            c.setShadow(offset: CGSize(width: 1, height: 3), blur: 7, color: ink(0x101322,0.24))
        }
        c.addPath(shape)
        c.drawPath(using: .eoFill)
        c.restoreGState()
    }

    func finish(_ r: CGRect, index: Int) {
        if poster.dense && poster.mode != .cinema {
            if poster.mode == .instant && !poster.full && index%3 != 2 {
                let d = min(r.width,r.height)
                c.setFillColor(index.isMultiple(of: 2) ? ink(0xffdf9b,0.86) : ink(0xffb5b2,0.83))
                c.fill(CGRect(x:r.midX-d*0.14, y:r.minY-d*0.041, width:d*0.28, height:d*0.067))
            }
            return
        }
        let d = min(r.width,r.height)
        let number = String(format: "%02d", index+1)
        switch poster.mode {
        case .instant:
            if caption {
                label("Nº \(number)",r.minX+d*0.013,r.maxY+d*0.077,d*0.047,ink(0x384456))
            }
            if !poster.full && (index%3 != 2) {
                c.saveGState()
                c.translateBy(x: r.midX, y: r.minY-d*0.023)
                c.rotate(by: index.isMultiple(of: 2) ? -0.09 : 0.06)
                c.setFillColor(index.isMultiple(of: 2) ? ink(0xffdf9b,0.87) : ink(0xffb5b2,0.85))
                c.fill(CGRect(x: -d*0.19, y: -d*0.051, width: d*0.38, height: d*0.102))
                c.restoreGState()
            }
        case .postage:
            if caption {
                label("POSTE  •  \(number)",r.minX,r.maxY+d*0.037,d*0.027,ink(0x1c4a50))
                label("50",r.maxX,r.maxY+d*0.043,d*0.042,ink(0x1c4a50),font: "Georgia-Bold",anchor: 1)
            }
        case .cinema:
            if caption && !poster.full {
                c.setFillColor(ink(0x101010,0.72))
                c.fill(CGRect(x: r.minX, y: r.minY, width: d*0.27, height: d*0.097))
                label("▶  \(number)",r.minX+d*0.046,r.minY+d*0.067,d*0.052,ink(0xffc566))
            }
        case .orbit:
            if !poster.full {
                c.setStrokeColor(pen.copy(alpha: 0.7)!)
                c.setLineWidth(1.7)
                c.strokeEllipse(in: r.insetBy(dx: -6, dy: -6))
            }
        case .garden:
            if !poster.full && poster.slots[index].mask == .leaf {
                star(r.minX + d*0.12, r.minY + d*0.12, d*0.12, ink(0x4242a4), rays: 8, inner: 0.5)
                star(r.maxX - d*0.14, r.maxY - d*0.14, d*0.11, ink(0xffed62), rays: 5, inner: 0.45)
            }
        default: break
        }
    }

    func overprint() {
        if poster.mode == .postage && !poster.full {
            c.saveGState()
            let color = ink(0x173e52,0.8)
            if poster.dense {
                c.translateBy(x: 912, y: h-66)
                c.scaleBy(x: 0.5, y: 0.5)
            } else { c.translateBy(x: 825, y: h-141) }
            c.rotate(by: -0.24)
            c.setStrokeColor(color)
            for d in [CGFloat(76), 90] {
                c.setLineWidth(d == 76 ? 2 : 6)
                c.strokeEllipse(in: CGRect(x: -d, y: -d, width: d*2, height: d*2))
            }
            for j in -2...2 {
                let y = CGFloat(j)*18
                c.move(to: CGPoint(x: -302, y: y))
                for x in [CGFloat(-302),-235,-168] {
                    c.addCurve(to: CGPoint(x: x+67, y: y), control1: CGPoint(x: x+27, y: y-21),
                               control2: CGPoint(x: x+38, y: y+21))
                }
                c.setLineWidth(5)
                c.strokePath()
            }
            if caption {
                label("BY AIR", 0, 10, 28, color, anchor: 0.5)
                star(0,-40,14,color,rays: 5,inner: 0.48)
                star(0,40,14,color,rays: 5,inner: 0.48)
            }
            c.restoreGState()
        }
        if poster.mode == .instant && !poster.full && !poster.dense {
            star(69,h*0.57,52,ink(0xffe778),rays: 5,inner: 0.46)
            star(910,h*0.35,40,ink(0xffed8a),rays: 4)
            star(954,h*0.32,15,pen)
        }
    }
}
