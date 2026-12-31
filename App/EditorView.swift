import SwiftUI

struct EditorView: View {
    @ObservedObject var model: Workspace
    let plan: CanvasPlan
    @Binding var picker: Bool
    @Binding var files: Bool
    @Binding var sorting: Bool
    @Binding var fullScreen: Bool

    @State private var templates = false
    @State private var boardEditor = false
    #if DEBUG && targetEnvironment(simulator)
    @State private var openedDemo = false
    #endif
    @State private var adjusting = false
    private var many: Bool { model.photos.count >= 6 }
    private var mode: Arrangement { model.options.arrangement }
    private var controlHeight: CGFloat {
        mode == .grid ? 495 : (mode.creative ? 416 : 456)
    }
    private var sizeHint: String {
        guard model.options.aligned else { return plan.limited ? "按比例缩小" : "像素 1 : 1" }
        guard let first = plan.tiles.first else { return "" }
        switch mode {
        case .down: return "等宽 \(first.size.width) px"
        case .across: return "等高 \(first.size.height) px"
        default: return "统一网格"
        }
    }
    private var sizeControls: some View {
        HStack(spacing: 12) {
            Picker("尺寸", selection: $model.options.sizing) {
                ForEach(Sizing.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            Text(sizeHint).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.75).frame(width: 106, alignment: .trailing)
        }
    }
    private var layouts: some View {
        HStack(spacing: 5) {
            ForEach(Arrangement.basic, id: \.self) { item in
                Button { model.options.arrangement = item } label: {
                    Text(item.rawValue).fontWeight(.semibold)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(mode == item ? Color.pine.opacity(0.15) : .clear, in: .rect(cornerRadius: 10))
                        .contentShape(Rectangle())
                }.foregroundStyle(mode == item ? Color.pine : Color.secondary)
            }
            Divider().frame(height: 18)
            Button { boardEditor = true } label: {
                Label("画布", systemImage: "rectangle.split.2x2")
                    .fontWeight(.bold).frame(minWidth: 66, minHeight: 38)
                    .background(Color.pine.opacity(mode == .canvas ? 0.17 : 0.06), in: .rect(cornerRadius: 10))
            }.accessibilityIdentifier("boardEditor")
            Button { templates = true } label: {
                let active = mode.creative && mode != .canvas
                Text(active ? mode.rawValue : "模板")
                    .fontWeight(.semibold).frame(minWidth: active ? 74 : 50, minHeight: 38)
                    .background(active ? Color.pine.opacity(0.15) : .clear, in: .rect(cornerRadius: 10))
            }.accessibilityIdentifier("templates")
        }
    }

    var body: some View {
        GeometryReader { proxy in
            if many && proxy.size.height > 480 {
                multiEditor
            } else {
                compactEditor(proxy)
            }
        }
        .fullScreenCover(isPresented: $boardEditor) { BoardEditor(model: model) }
        .sheet(isPresented: $templates) { TemplateGallery(model: model) }
        #if DEBUG && targetEnvironment(simulator)
        .onChange(of: model.busy, initial: true) { _, busy in
            guard !openedDemo, busy == nil, !model.photos.isEmpty else { return }
            openedDemo = true
            if ProcessInfo.processInfo.arguments.contains("-board") { boardEditor = true }
            if ProcessInfo.processInfo.arguments.contains("-templates") { templates = true }
        }
        #endif
    }

    private var info: some View {
        HStack {
            Text(model.photos.count > 1 ? "长按拖动换位" : "1 张")
                .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            Spacer()
            Text("\(plan.size.label) px").font(.subheadline.monospacedDigit().weight(.semibold))
            Button { model.showingSettings = true } label: {
                HStack(spacing: 4) {
                    Text(model.options.encoding.name)
                    Image(systemName: "chevron.down").imageScale(.small)
                }.font(.caption.bold()).padding(.horizontal, 7).padding(.vertical, 5)
                    .background(Color.pine.opacity(0.12), in: .rect(cornerRadius: 7))
            }.accessibilityLabel("导出设置")
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            if !many { layouts }
            if !mode.creative { sizeControls }
            if model.options.arrangement == .grid {
                Stepper("网格列数    \(min(model.photos.count, model.options.columns))",
                        value: Binding(get: { min(max(2, model.photos.count), model.options.columns) },
                                       set: { model.options.columns = $0 }),
                        in: 2...max(2, min(8, model.photos.count)))
                    .disabled(model.photos.count <= 2)
            }
            if mode.isPoster {
                PosterControls(options: $model.options, many: many, margin: plan.margin)
            } else {
                SpacingControls(options: $model.options, plan: plan)
            }
            HStack {
                Menu {
                    Picker("底色", selection: $model.options.paper) {
                        ForEach(Paper.allCases, id: \.self) { value in
                            Text(value == .clear && model.options.encoding.lossy ? "透明（压缩后为白底）" : value.rawValue).tag(value)
                        }
                    }
                } label: {
                    Label(mode.isPoster && model.options.paper == .auto ? "主题底色" : model.options.background.rawValue, systemImage: "circle.lefthalf.filled")
                }
                Spacer()
                if mode.creative || (model.options.aligned && mode != .grid) {
                    Text(mode == .film || mode == .print ? "间距按装饰框边缘计算" :
                         mode == .canvas ? "点「画布」调分格和取景" :
                         mode.isPoster ? "自带装帧 · 可另加外框" :
                         Arrangement.adaptive.contains(mode) ? "整图 · 等比排版" : mode.creative ? "创意模板" : "等比缩放")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Menu {
                        Picker("对齐", selection: $model.options.placement) {
                            ForEach(Placement.allCases, id: \.self) { Text(title(for: $0)).tag($0) }
                        }
                    } label: {
                        Label(title(for: model.options.placement), systemImage: "text.aligncenter")
                    }
                }

            }.font(.subheadline.weight(.medium))
        }.font(.subheadline).padding(.horizontal, 15).padding(.vertical, 10)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 20))
    }

    private var exportButton: some View {
        Button(action: model.export) {
            Label(model.options.encoding.lossy ? "导出 \(model.options.encoding.name) · \(model.options.encoding.quality)%" :
                  model.options.aligned ? "导出高清 PNG" : "导出原尺寸 PNG", systemImage: "square.and.arrow.up")
        }.buttonStyle(MainButton()).disabled(!plan.fits).opacity(plan.fits ? 1 : 0.45)
        .accessibilityIdentifier("export")
    }

    private var multiEditor: some View {
        VStack(spacing: 9) {
            Group {
                if mode == .canvas {
                    // A chosen aspect should remain visible edge to edge on return.
                    InteractiveCanvas(model: model, plan: plan) { fullScreen = true }
                        .aspectRatio(CGFloat(plan.size.width)/CGFloat(plan.size.height), contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    PhotoViewport(size: plan.size) {
                        InteractiveCanvas(model: model, plan: plan) { fullScreen = true }
                    }
                }
            }
            .frame(minHeight: 102)
            .clipped()
            HStack(spacing: 7) {
                Button { fullScreen = true } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").frame(width: 26, height: 29)
                }.accessibilityLabel("全屏查看")
                info
            }
            if plan.limited || !plan.fits {
                Text(plan.fits ? "已按导出上限缩小，请确认尺寸" : "超出上限，请减少张数或间距")
                    .font(.caption).foregroundStyle(.orange)
            }
            layouts.font(.subheadline)
            if adjusting {
                controls.fixedSize(horizontal: false, vertical: true)
            } else {
                filmstrip
            }
            HStack(spacing: 12) {
                Button { adjusting.toggle() } label: {
                    Label(adjusting ? "收起" : "调整", systemImage: adjusting ? "chevron.down" : "slider.horizontal.3")
                        .font(.subheadline.bold()).frame(minWidth: 92, minHeight: 56)
                        .background(Color.pine.opacity(0.1), in: .rect(cornerRadius: 16))
                }.accessibilityIdentifier("manyAdjust")
                exportButton
            }
        }.padding(.horizontal, 14).padding(.bottom, 8)
    }

    private func compactEditor(_ proxy: GeometryProxy) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                InteractiveCanvas(model: model, plan: plan) { fullScreen = true }
                    .padding(14)
                    .frame(height: max(170, proxy.size.height - controlHeight))
                    .frame(maxWidth: .infinity)
                    .background(.quinary, in: .rect(cornerRadius: 21))
                    .overlay(alignment: .bottomTrailing) {
                        Button { fullScreen = true } label: {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.footnote.bold()).padding(10).background(.regularMaterial, in: .circle)
                        }.padding(6).accessibilityLabel("全屏查看")
                    }
                info
                if many { layouts }
                filmstrip
                controls
                if !plan.fits {
                    Text("超出当前输出上限，请减少张数、缩小间距或调整布局。").font(.footnote).foregroundStyle(.orange)
                }
                if plan.limited {
                    Text(model.options.encoding.lossy ? "已按导出设置缩小，请确认上方尺寸。" : "已按安全上限等比调整，请确认上方的输出尺寸。").font(.footnote).foregroundStyle(.orange)
                }
                exportButton
                Text("\(model.options.encoding.preset.rawValue)  ·  \(model.profile)  ·  8 位 SDR")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal, 18).padding(.bottom, 14)
        }.scrollBounceBehavior(.basedOnSize)
    }

    private var filmstrip: some View {
        HStack(spacing: 12) {
            Menu {
                Button { picker = true } label: { Label("选择照片", systemImage: "photo") }
                Button { files = true } label: { Label("从文件导入", systemImage: "folder") }
            } label: {
                Image(systemName: "plus").font(.title3.weight(.semibold)).frame(width: 48, height: 54)
                    .background(Color.pine.opacity(0.11), in: .rect(cornerRadius: 12))
            }.disabled(model.room == 0).accessibilityLabel("添加图片")
            ScrollView(.horizontal) {
                HStack(spacing: 7) {
                    ForEach(Array(model.photos.enumerated()), id: \.element.id) { index, photo in
                        Button { sorting = true } label: {
                            Image(uiImage: photo.thumbnail).resizable().scaledToFill()
                                .frame(width: 54, height: 54).clipShape(.rect(cornerRadius: 10))
                                .overlay(alignment: .bottomLeading) {
                                    Text("\(index + 1)").font(.caption2.bold()).foregroundStyle(.white)
                                        .frame(width: 18, height: 18).background(.black.opacity(0.65), in: .circle)
                                        .padding(3)
                                }
                        }.accessibilityLabel("调整第 \(index+1) 张")
                    }
                }
            }.scrollIndicators(.hidden)
            Button { sorting = true } label: {
                VStack(spacing: 3) {
                    Image(systemName: "arrow.up.arrow.down").font(.headline)
                    Text("排序").font(.caption)
                }.frame(minWidth: 42, minHeight: 48)
            }
        }
    }

    private func title(for placement: Placement) -> String {
        if placement == .center { return "居中" }
        switch model.options.arrangement {
        case .down: return placement == .start ? "靠左" : "靠右"
        case .across: return placement == .start ? "靠上" : "靠下"
        default: return placement == .start ? "左上" : "右下"
        }
    }
}

struct Composition: View {
    let photos: [Photo]
    let plan: CanvasPlan
    let paper: Paper
    var body: some View {
        Canvas { context, size in
            let fit = CanvasFit(plan: plan, viewport: size)
            let factor = fit.factor, box = fit.box
            context.fill(Path(box), with: .color(paper == .clear ? .white : paper.color))
            if paper == .clear {
                context.clip(to: Path(box))
                let step = max(9.0, max(box.width, box.height) / 180)
                var checks = Path()
                for row in 0...Int(box.height / step) {
                    for col in stride(from: row % 2, through: Int(box.width / step), by: 2) {
                        checks.addRect(CGRect(x: box.minX + CGFloat(col) * step, y: box.minY + CGFloat(row) * step,
                                              width: step, height: step))
                    }
                }
                context.fill(checks, with: .color(.black.opacity(0.09)))
            }
            if let poster = plan.poster {
                guard photos.count >= poster.slots.count else { return }
                context.withCGContext { c in
                    c.translateBy(x: box.minX, y: box.minY)
                    c.scaleBy(x: factor, y: factor)
                    try? poster.paint(in: c, size: plan.size) { index in
                        guard let frame = photos[index].thumbnail.cgImage else { throw JoinError.unreadable }
                        return (frame, photos[index].source.size, .identity)
                    }
                }
                return
            }
            for mark in plan.marks {
                let rect = CGRect(x: box.minX + CGFloat(mark.x) * factor, y: box.minY + CGFloat(mark.y) * factor,
                                  width: CGFloat(mark.width) * factor, height: CGFloat(mark.height) * factor)
                context.fill(Path(rect), with: .color(mark.ink.color))
            }
            for band in plan.bands {
                for tile in band.tiles where photos.indices.contains(tile.index) {
                    let rect = fit.frame(tile)
                    let photo = photos[tile.index]
                    if let crop = tile.crop, let image = photo.thumbnail.cgImage {
                        context.withCGContext { c in
                            c.saveGState()
                            c.translateBy(x: rect.minX, y: rect.maxY)
                            c.scaleBy(x: 1, y: -1)
                            crop.paint(image, size: photo.source.size, transform: .identity, in: rect.size, context: c)
                            c.restoreGState()
                        }
                    } else {
                        context.draw(Image(uiImage: photo.thumbnail), in: rect)
                    }
                }
            }
        }.shadow(color: .black.opacity(0.15), radius: 6, y: 3)
    }
}

struct InspectView: View {
    @ObservedObject var model: Workspace
    let plan: CanvasPlan
    @Environment(\.dismiss) private var dismiss
    @State private var zoom: CGFloat = 1
    var body: some View {
        VStack {
            HStack {
                Text("\(plan.size.label) px").font(.subheadline.monospacedDigit())
                Spacer()
                Button("完成") { dismiss() }.fontWeight(.semibold)
            }.padding()
            GeometryReader { proxy in
                let width = proxy.size.width, height = proxy.size.height
                let ratio = CGFloat(plan.size.width) / CGFloat(plan.size.height)
                let w = min(width, height * ratio), h = w / ratio
                ScrollView([.horizontal, .vertical]) {
                    InteractiveCanvas(model: model, plan: plan)
                        .frame(width: w * zoom, height: h * zoom)
                        .frame(minWidth: width, minHeight: height)
                }
                .overlay(alignment: .bottom) {
                    HStack {
                        Button("全图") { zoom = 1 }
                        Button("适宽") { zoom = min(40, width / w) }
                        Button("适高") { zoom = min(40, height / h) }
                        Button { zoom = max(1, zoom / 2) } label: { Image(systemName: "minus.magnifyingglass") }
                        Button { zoom = min(40, zoom * 2) } label: { Image(systemName: "plus.magnifyingglass") }
                    }
                    .buttonStyle(.bordered).padding(10).background(.ultraThinMaterial, in: .capsule).padding(.bottom)
                }
            }
        }.background(Color.canvas.ignoresSafeArea())
    }
}
