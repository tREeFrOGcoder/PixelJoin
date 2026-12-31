// Run 'swift Tools/Artwork.swift' at repository root to redraw the icon and sample tiles.
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func color(_ code: Int, _ opacity: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat(code >> 16) / 255, green: CGFloat(code >> 8 & 255) / 255,
            blue: CGFloat(code & 255) / 255, alpha: opacity)
}

func draw(_ icon: Bool) -> CGImage {
    let w = icon ? 1024 : 1600, h = icon ? 1024 : 1200
    let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 4 * w,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.translateBy(x: 0, y: CGFloat(h))
    c.scaleBy(x: CGFloat(w) / 1000, y: -CGFloat(h) / 1000)
    func fill(_ hex: Int, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ a: CGFloat = 1) {
        c.setFillColor(color(hex, a)); c.fill(CGRect(x: x, y: y, width: width, height: height))
    }
    func gradient(_ hex: [Int], _ start: CGFloat, _ end: CGFloat) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                           colors: hex.map {color($0)} as CFArray, locations: nil)!
        c.drawLinearGradient(g, start: CGPoint(x: 0, y: start), end: CGPoint(x: 0, y: end), options: [])
    }
    func polygon(_ hex: Int, _ points: [(CGFloat, CGFloat)]) {
        c.beginPath()
        for (i, p) in points.enumerated() {
            let at = CGPoint(x: p.0, y: p.1)
            if i == 0 { c.move(to: at) } else { c.addLine(to: at) }
        }
        c.closePath(); c.setFillColor(color(hex)); c.fillPath()
    }
    var seed: UInt32 = 42
    func random() -> CGFloat {
        seed = 1664525 &* seed &+ 1013904223
        return CGFloat(seed >> 8) / 16777216
    }
    func pine(_ hex: Int, _ x: CGFloat, _ y: CGFloat, _ height: CGFloat) {
        fill(hex, x - height * 0.015, y - height * 0.55, height * 0.03, height * 0.58)
        for level in 0..<5 {
            let t = CGFloat(level) * 0.133
            let r = height * (0.068 + t * 0.135)
            let a = y - height * (1 - t)
            polygon(hex, [(x, a), (x-r, a+height*0.34), (x, a+height*0.29), (x+r, a+height*0.34)])
        }
    }
    gradient([0x65c4c0, 0xffedbe, 0xffbc71], 0, 610)
    let sun = icon ? CGRect(x: 584, y: 128, width: 306, height: 306)
                   : CGRect(x: 616, y: 136, width: 210, height: 280)
    c.setFillColor(color(0xff623d)); c.fillEllipse(in: sun)
    if !icon {
        for _ in 0..<18 {
            fill(0xfff6d8, 420+random()*600, 270+random()*118, 26+random()*152, random()*7+1, 0.45)
        }
        for (x,y,s) in [(190.0,244.0,26.0),(258,164,19),(323,228,12)] {
            c.setLineCap(.round); c.setLineWidth(s * 0.17); c.setStrokeColor(color(0x183f49))
            c.move(to: CGPoint(x:x-s, y:y-s*0.3))
            c.addQuadCurve(to: CGPoint(x:x, y:y+s*0.33), control: CGPoint(x:x-s*0.25, y:y-s*0.28))
            c.addQuadCurve(to: CGPoint(x:x+s, y:y-s*0.43), control: CGPoint(x:x+s*0.18, y:y-s*0.27))
            c.strokePath()
        }
    }
    polygon(0xe99a68, [(0,480),(206,397),(395,502),(625,332),(719,410),(818,366),(1000,460),(1000,690),(0,690)])
    polygon(0x499e99, [(0,480),(274,293),(535,516),(653,462),(713,508),(1000,307),(1000,650),(0,650)])
    polygon(0xffedc9, [(182,359),(274,293),(364,370),(302,351),(288,367),(260,343),(235,360),(233,346)])
    polygon(0x1b7376, [(0,289),(130,401),(205,429),(320,526),(535,586),(692,555),(893,404),(1000,395),(1000,700),(0,700)])
    gradient([0xffcd86, 0x70c8b7, 0x147378], 606, 1000)
    for i in 0..<150 {
        let depth = CGFloat(i) / 150
        fill(0xffefaa, 689-depth*167+random()*66, 607+depth*388, 10+random()*156, 1+random()*6, 0.66-depth*0.6)
        fill(0xfff4c5, random()*1000, 608+depth*390, random()*100, random()*4, random()*0.5)
    }
    polygon(0x0b525c, [(1000,396),(899,486),(775,581),(583,643),(1000,643)])
    polygon(0x094752, [(0,418),(105,488),(247,610),(518,699),(0,699)])
    if !icon {
        for i in 0..<122 {
            let x = CGFloat(i) * 3
            pine(0x094752, x, 470+0.6*x, (30+random()*118)*(1-x/400))
            pine(0x0b525c, 1000-x, 457+0.53*x, (28+random()*88)*(1-x/400))
        }
        // A small sail and its reflection break up the open water.
        polygon(0xfff8df, [(563,633),(563,753),(504,748)])
        polygon(0xff753d, [(572,665),(572,752),(608,752)])
        polygon(0x103b42, [(495,761),(618,761),(603,781),(513,781)])
        for i in 0..<8 { fill(0xffe6b9, 516+random()*40, 791+CGFloat(i)*8, 12+random()*62, 4, 0.7) }
    }
    polygon(0x063d43, [(0,650),(152,716),(250,834),(600,1000),(0,1000)])
    polygon(0x062f39, [(1000,638),(871,815),(586,1000),(1000,1000)])
    for i in 0..<(icon ? 10 : 65) {
        let x = random() * 310
        let h = (icon ? 155 : 110+random()*280)*(1-x/360)
        pine(0x063d43, x, 720+0.54*x, h)
        pine(0x062f39, 1000-x, 761+0.68*x, 0.88*h)
        if i % 2 == 0 { pine(0x062f39, x, 937+0.18*x, h) }
    }
    if icon {
        fill(0xfff7dd, 448, 0, 51, 1000)
        fill(0xfff7dd, 0, 484, 475, 49)
        fill(0xfff7dd, 470, 555, 530, 49)
    }
    return c.makeImage()!
}

let assets = URL(fileURLWithPath: "App/Assets.xcassets", isDirectory: true)
func save(_ image: CGImage, _ relative: String) {
    let file = assets.appendingPathComponent(relative)
    let dest = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    precondition(CGImageDestinationFinalize(dest))
}
save(draw(true), "AppIcon.appiconset/AppIcon.png")
let sample = draw(false)
for i in 0..<4 {
    let name = "Lake\(i)"
    let dir = assets.appendingPathComponent(name + ".imageset", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let catalog = """
    {"images":[{"filename":"\(name).png","idiom":"universal","scale":"1x"}],
     "info":{"author":"xcode","version":1}}
    """
    try catalog.write(to: dir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
    let box = CGRect(x: i%2 * 800, y: i/2 * 600, width: 800, height: 600)
    save(sample.cropping(to: box)!, "\(name).imageset/\(name).png")
}
