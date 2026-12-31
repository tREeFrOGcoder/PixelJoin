import SwiftUI

/// Keep at most one full-size decoder active while the user switches files or pans.
private actor DetailDecoder {
    static let shared = DetailDecoder()
    func read(_ file: ResultFile, rect: CGRect?) throws -> CGImage {
        try Task.checkCancellation()
        return try autoreleasepool {
            try ExportPixels.read(file.url, size: file.size, p3: file.p3, rect: rect)
        }
    }
}

struct ExportDetail: View {
    let file: ResultFile
    @Environment(\.displayScale) private var scale
    @State private var zoom = 0
    @State private var center = CGPoint(x: 0.5, y: 0.5)
    @State private var decoded: CGImage?
    @State private var failed = false
    @GestureState private var translation: CGSize = .zero

    private struct Request: Equatable {
        let id: UUID
        let region: CGRect?
    }

    private func crop(_ viewport: CGSize) -> CGRect? {
        guard zoom > 0 else { return nil }
        let w = CGFloat(file.size.width), h = CGFloat(file.size.height)
        let width = min(w, max(1, floor(viewport.width*scale/CGFloat(zoom))))
        let height = min(h, max(1, floor(viewport.height*scale/CGFloat(zoom))))
        return CGRect(x: min(w-width, max(0, (w*center.x-width/2).rounded())),
                      y: min(h-height, max(0, (h*center.y-height/2).rounded())),
                      width: width, height: height)
    }

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { proxy in
                let request = Request(id: file.id, region: crop(proxy.size))
                let width = CGFloat(file.size.width), height = CGFloat(file.size.height)
                let fit = min(proxy.size.width/width, proxy.size.height/height)
                let surface = zoom == 0 ? CGSize(width:width*fit,height:height*fit) : proxy.size
                ZStack {
                    Color.black.opacity(0.045)
                    if let decoded {
                        let image = Image(decorative: decoded, scale: scale)
                        if zoom == 0 {
                            // Sampled PNG thumbnails can be one pixel off in aspect.
                            // Use the same file dimensions for the image, hits and zoom.
                            image.resizable()
                                .accessibilityElement().accessibilityAddTraits(.isImage)
                                .accessibilityLabel("导出全图").accessibilityIdentifier("exportedImage")
                        } else {
                            image.resizable().interpolation(.none)
                                .frame(width: CGFloat(decoded.width*zoom)/scale, height: CGFloat(decoded.height*zoom)/scale)
                                .offset(translation)
                                .accessibilityElement().accessibilityAddTraits(.isImage).accessibilityLabel("原像素细节")
                                .accessibilityIdentifier("pixelDetail")
                        }
                    } else if failed {
                        Text("无法读取细节，仍可保存文件。").font(.footnote)
                    } else { ProgressView("读取成片…").font(.caption) }
                }
                .frame(width: surface.width, height: surface.height)
                .clipped()
                .contentShape(Rectangle())
                .onTapGesture { p in
                    if zoom == 0 {
                        guard fit > 0 else { return }
                        let x = p.x/surface.width
                        let y = p.y/surface.height
                        guard (0...1).contains(x), (0...1).contains(y) else { return }
                        center = CGPoint(x: x, y: y)
                        zoom = 1
                    } else { zoom = 0 }
                }
                .simultaneousGesture(DragGesture(minimumDistance: 6)
                    .updating($translation) { value, state, _ in
                        if zoom > 0 { state = value.translation }
                    }
                    .onEnded { value in
                        guard let region = request.region, zoom > 0 else { return }
                        let ratio = scale/CGFloat(zoom)
                        let x = (region.midX-value.translation.width*ratio)/CGFloat(file.size.width)
                        let y = (region.midY-value.translation.height*ratio)/CGFloat(file.size.height)
                        center = CGPoint(x: min(1,max(0,x)), y: min(1,max(0,y)))
                    }, including: zoom > 0 ? .all : .subviews)
                .position(x:proxy.size.width/2, y:proxy.size.height/2)
                .task(id: request) {
                    decoded = nil
                    failed = false
                    do {
                        let image = try await DetailDecoder.shared.read(file, rect: request.region)
                        if !Task.isCancelled { decoded = image }
                    } catch { if !Task.isCancelled { failed = true } }
                }
            }.frame(height: 214)
            Picker("成片细节", selection: $zoom) {
                Text("全图").tag(0)
                Text("100%").tag(1)
                Text("200%").tag(2)
                Text("400%").tag(4)
            }.pickerStyle(.segmented)
            Text(zoom == 0 ? "点图查看该处的真实像素" : "拖动查看细节，点击回到全图")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
