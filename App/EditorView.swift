import SwiftUI

struct EditorView: View {
    @ObservedObject var model: Workspace
    let plan: CanvasPlan
    @Binding var picker: Bool
    @Binding var files: Bool
    @Binding var sorting: Bool
    @Binding var fullScreen: Bool

    @State private var templates = false
    private var mode: Arrangement { model.options.arrangement }
    private var controlHeight: CGFloat {
        mode == .grid ? 474 : (mode.creative ? 390 : 432)
    }
    private var sizeHint: String {
        guard model.options.aligned else { return "像素 1 : 1" }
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
            Button { templates = true } label: {
                Label(mode.creative ? mode.rawValue : "模板", systemImage: "square.grid.3x2.fill")
                    .fontWeight(.semibold).frame(minWidth: 84, minHeight: 36)
                    .background(mode.creative ? Color.pine.opacity(0.15) : .clear, in: .rect(cornerRadius: 10))
            }.accessibilityIdentifier("templates")
        }
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 14) {
                    Button { fullScreen = true } label: {
                        Composition(photos: model.photos, plan: plan, paper: model.options.background)
                            .padding(18)
                            .frame(height: max(180, proxy.size.height - controlHeight))
                            .frame(maxWidth: .infinity)
                            .background(.quinary, in: .rect(cornerRadius: 21))
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .font(.footnote.bold()).padding(10).background(.regularMaterial, in: .circle).padding(8)
                            }
                    }.buttonStyle(.plain).accessibilityLabel("放大预览")
                    HStack {
                        Text("\(model.photos.count) 张").font(.subheadline.weight(.medium))
                        Spacer()
                        Text("\(plan.size.label) px").font(.subheadline.monospacedDigit().weight(.semibold))
                        Text("PNG").font(.caption2.bold()).padding(.horizontal, 6).padding(.vertical, 4)
                            .background(Color.pine.opacity(0.12), in: .rect(cornerRadius: 5)).foregroundStyle(Color.pine)
                    }
                    filmstrip
                    VStack(spacing: 12) {
                        layouts
                        if !mode.creative { sizeControls }
                        if model.options.arrangement == .grid {
                            Stepper("网格列数    \(min(model.photos.count, model.options.columns))",
                                    value: Binding(get: { min(max(2, model.photos.count), model.options.columns) },
                                                   set: { model.options.columns = $0 }),
                                    in: 2...max(2, min(8, model.photos.count)))
                                .disabled(model.photos.count <= 2)
                        }
                        HStack(spacing: 12) {
                            Text("间距")
                            Slider(value: Binding(get: { Double(model.options.gap) },
                                                  set: { model.options.gap = Int($0) }), in: 0...256, step: 1)
                                .accessibilityLabel("间距像素")
                            Menu {
                                ForEach([0, 1, 2, 4, 8, 16, 24, 32, 48, 64, 128, 256], id: \.self) { gap in
                                    Button("\(gap) px") { model.options.gap = gap }
                                }
                            } label: {
                                Text("\(model.options.gap) px").monospacedDigit().frame(minWidth: 53, minHeight: 34)
                            }
                        }
                        HStack {
                            Menu {
                                Picker("底色", selection: $model.options.paper) {
                                    ForEach(Paper.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                                }
                            } label: {
                                Label(model.options.background.rawValue, systemImage: "circle.lefthalf.filled")
                            }
                            Spacer()
                            if mode.creative || (model.options.aligned && mode != .grid) {
                                Text(mode.creative ? "创意模板" : "等比缩放").font(.caption).foregroundStyle(.secondary)
                            } else {
                                Menu {
                                    Picker("对齐", selection: $model.options.placement) {
                                        ForEach(Placement.allCases, id: \.self) { Text(title(for: $0)).tag($0) }
                                    }
                                } label: {
                                    Label(title(for: model.options.placement), systemImage: "text.aligncenter")
                                }
                            }
                            Spacer()
                            Toggle("外边距", isOn: $model.options.border).fixedSize()
                        }.font(.subheadline.weight(.medium))
                    }.font(.subheadline).padding(16)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: .rect(cornerRadius: 20))
                    if !plan.fits {
                        Text(JoinError.oversizedOutput.localizedDescription).font(.footnote).foregroundStyle(.orange)
                    }
                    if plan.limited {
                        Text("已按安全上限等比调整，请确认上方的输出尺寸。").font(.footnote).foregroundStyle(.orange)
                    }
                    Button(action: model.export) {
                        Label(model.options.aligned ? "导出高清 PNG" : "导出原尺寸 PNG", systemImage: "square.and.arrow.up")
                    }.buttonStyle(MainButton()).disabled(!plan.fits).opacity(plan.fits ? 1 : 0.45)
                    .accessibilityIdentifier("export")
                    Text("PNG 无损编码  ·  \(model.profile)  ·  8 位 SDR")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(.horizontal, 18).padding(.bottom, 14)
            }.scrollBounceBehavior(.basedOnSize)
        }
        .sheet(isPresented: $templates) { TemplateGallery(model: model) }
        #if DEBUG && targetEnvironment(simulator)
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("-templates") { templates = true }
        }
        #endif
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
            let factor = min(size.width / CGFloat(plan.size.width), size.height / CGFloat(plan.size.height))
            let box = CGRect(x: (size.width - CGFloat(plan.size.width) * factor) / 2,
                             y: (size.height - CGFloat(plan.size.height) * factor) / 2,
                             width: CGFloat(plan.size.width) * factor, height: CGFloat(plan.size.height) * factor)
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
            for mark in plan.marks {
                let rect = CGRect(x: box.minX + CGFloat(mark.x) * factor, y: box.minY + CGFloat(mark.y) * factor,
                                  width: CGFloat(mark.width) * factor, height: CGFloat(mark.height) * factor)
                context.fill(Path(rect), with: .color(mark.ink.color))
            }
            for band in plan.bands {
                for tile in band.tiles where photos.indices.contains(tile.index) {
                    let rect = CGRect(x: box.minX + CGFloat(tile.x) * factor, y: box.minY + CGFloat(tile.y) * factor,
                                      width: CGFloat(tile.size.width) * factor, height: CGFloat(tile.size.height) * factor)
                    context.draw(Image(uiImage: photos[tile.index].thumbnail), in: rect)
                }
            }
        }.shadow(color: .black.opacity(0.15), radius: 6, y: 3)
    }
}

struct InspectView: View {
    let photos: [Photo]
    let plan: CanvasPlan
    let paper: Paper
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
                    Composition(photos: photos, plan: plan, paper: paper)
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
