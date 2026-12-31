import SwiftUI

private struct BoardDraft {
    var photos: [Photo]
    var options: Options
    var sizes: [Pixels] { photos.map(\.source.size) }
    var board: Board {
        get { options.board! }
        set { options.board = newValue }
    }
    var oriented: [Pixels] { sizes.enumerated().map { board.crop(at: $0.offset).oriented($0.element) } }

    init(_ photos: [Photo], _ options: Options) {
        self.photos = photos
        self.options = options
        self.options.arrangement = .canvas
        let sizes = photos.map(\.source.size)
        let base = options.board ?? Board(sizes: sizes, ratio: Board.suggested(sizes))
        self.options.board = base.checked(for: sizes)
    }
}

struct BoardEditor: View {
    @ObservedObject var model: Workspace
    @Environment(\.dismiss) private var dismiss
    private enum Panel: String, CaseIterable {
        case layout = "排版", frames = "分格", crop = "取景", spacing = "间距"
        var icon: String {
            switch self {
            case .layout: "rectangle.split.3x3"
            case .frames: "arrow.up.left.and.down.right.and.arrow.up.right.and.down.left"
            case .crop: "crop"
            case .spacing: "square.dashed.inset.filled"
            }
        }
    }
    private struct Drag {
        let start: BoardDraft
        let index: Int
        let rect: CGRect
        let anchor: CGPoint
        var seam: Board.Seam?
        var snapped: CGFloat?
        var swapTarget: Int?
        var location: CGPoint?
    }
    @State private var draft: BoardDraft
    @State private var panel = Panel.layout
    @State private var selected = 0
    @State private var together = false
    @State private var snap: Bool
    @State private var drag: Drag?
    @State private var undo: [BoardDraft] = []
    @State private var redo: [BoardDraft] = []
    @State private var sliderStart: BoardDraft?
    @State private var customRatio = false
    @State private var lastSpacingChange = Date.distantPast
    @State private var options: [Board.Suggestion]
    @State private var isolate = false
    @State private var preserve = false
    private var detail: Bool { isolate && panel == .crop }

    init(model: Workspace) {
        self.model = model
        let copy = BoardDraft(model.photos, model.options)
        _draft = State(initialValue: copy)
        _options = State(initialValue: Board.suggestions(copy.oriented, ratio: copy.board.ratio))
        _snap = State(initialValue: model.snap)
    }

    private var current: Framing { draft.board.crop(at: selected) }
    private var showHandles: Bool { panel == .frames && drag?.location == nil }
    private var ratio: BoardRatio { draft.board.ratio }

    var body: some View {
        GeometryReader { proxy in
            if let plan = try? CanvasPlan(draft.sizes, draft.options) {
                let landscape = proxy.size.width > proxy.size.height * 1.3
                VStack(spacing: 8) {
                    header(plan)
                    if landscape {
                        HStack {
                            workspace(plan)
                            ScrollView { controls(plan) }.frame(width: min(355,proxy.size.width*0.46))
                        }
                    } else {
                        workspace(plan)
                        controls(plan)
                    }
                }
                .padding(.horizontal, 12).padding(.bottom, 8)
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .background(Color.canvas.ignoresSafeArea())
        .interactiveDismissDisabled()
        .sheet(isPresented: $customRatio) {
            RatioSheet(initial: ratio, apply: setRatio)
                .presentationDetents([.height(295)])
        }
        .onChange(of: draft.oriented) { _, _ in refreshIdeas() }
        .onChange(of: panel) { _, next in
            if next != .crop { isolate = false }
        }
        .onChange(of: ratio) { _, _ in refreshIdeas() }
        #if DEBUG && targetEnvironment(simulator)
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("-handles") {
                selected = draft.photos.count/2
                panel = .frames
            }
        }
        #endif
    }

    private func header(_ plan: CanvasPlan) -> some View {
        HStack(spacing: 4) {
            Button("取消") { dismiss() }.frame(minWidth: 46, minHeight: 44)
                .accessibilityIdentifier("boardCancel")
            Spacer()
            Button {
                if let prior = undo.popLast() { redo.append(draft); draft = prior }
            } label: { Image(systemName:"arrow.uturn.backward").frame(width: 40,height: 44) }
                .disabled(undo.isEmpty).accessibilityLabel("撤销").accessibilityIdentifier("boardUndo")
            Text("画布").font(.headline).foregroundStyle(Color.ink).padding(.horizontal, 5)
            Button {
                if let next = redo.popLast() { undo.append(draft); draft = next }
            } label: { Image(systemName:"arrow.uturn.forward").frame(width: 40,height: 44) }
                .disabled(redo.isEmpty).accessibilityLabel("重做").accessibilityIdentifier("boardRedo")
            Spacer()
            Button {
                model.photos = draft.photos
                model.options = draft.options
                dismiss()
            } label: {
                Text("应用").font(.subheadline.bold()).frame(width: 58,height: 36)
                    .foregroundStyle(Color.canvas).background(Color.pine, in: .capsule)
            }.disabled(!plan.fits).opacity(plan.fits ? 1 : 0.45).accessibilityIdentifier("boardApply")
        }.font(.body.weight(.medium))
    }

    private func workspace(_ plan: CanvasPlan) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text("\(ratio.label)  ·  \(plan.size.label) px")
                Spacer()
                if detail {
                    Button { selected = (selected+draft.photos.count-1)%draft.photos.count } label: {
                        Image(systemName:"chevron.left").frame(width: 26,height: 25)
                    }.accessibilityLabel("上一张")
                    Text("\(selected+1)/\(draft.photos.count)  ·  \(coverage(plan))").accessibilityIdentifier("boardStats")
                    Button { selected = (selected+1)%draft.photos.count } label: {
                        Image(systemName:"chevron.right").frame(width: 26,height: 25)
                    }.accessibilityLabel("下一张")
                } else if panel == .frames || panel == .crop {
                    let cell = draft.board.cells[selected]
                    let total = draft.sizes.count
                    let label = panel == .crop ? coverage(plan) :
                        "占比 \(Int((cell.width*cell.height*100).rounded()))%"
                    Text("\(selected+1)/\(total)  ·  \(label)").accessibilityIdentifier("boardStats")
                } else if panel == .layout {
                    Button { preserve.toggle() } label: {
                        Label(preserve ? "换画幅保留分格" : "换画幅自动重排",
                              systemImage: preserve ? "lock.fill" : "lock.open")
                    }.foregroundStyle(Color.pine).accessibilityIdentifier("keepCells")
                } else {
                    Text("\(draft.sizes.count) 张  ·  间距 \(plan.gap) px")
                }
            }.font(.caption.weight(.medium).monospacedDigit()).frame(minHeight: 26).foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.8)
            GeometryReader { geo in
                let visible = displayPlan(plan)
                let fit = CanvasFit(plan: visible, viewport: geo.size)
                ZStack {
                    Composition(photos: draft.photos, plan: visible, paper: draft.options.background)
                        .allowsHitTesting(false).accessibilityHidden(true)
                    guides(fit).allowsHitTesting(false).accessibilityHidden(true)
                    BoardSurface(allowSwap: { point in
                        let p = CGPoint(x: point.x+fit.box.minX, y: point.y+fit.box.minY)
                        return !detail && handle(p, fit: fit) == nil
                    }) { event in interact(event, fit: fit) }
                        .frame(width: fit.box.width, height: fit.box.height)
                        .position(x: fit.box.midX, y: fit.box.midY)
                }
                .onChange(of: geo.size) { _, _ in
                    if let drag { draft = drag.start; self.drag = nil }
                }
            }.padding(.horizontal, 5).padding(.vertical, 5).frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(plan.fits ? instruction : "间距过大，请调小间距或提高导出上限")
                .font(.footnote.weight(.medium)).foregroundStyle(plan.fits ? Color.secondary : .orange)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private func displayPlan(_ plan: CanvasPlan) -> CanvasPlan {
        guard detail else { return plan }
        let tile = plan.tiles[selected]
        let focused = CanvasPlan.Tile(index:selected,x:0,y:0,size:tile.size,crop:tile.crop)
        return CanvasPlan(size:tile.size,bands:[.init(start:0,height:tile.size.height,tiles:[focused])])
    }

    private var instruction: String {
        if drag?.location != nil { return "移到另一张上松手交换，移出画布取消" }
        switch panel {
        case .layout: return "点照片调分格  ·  长按换位  ·  双指缩放"
        case .frames: return draft.photos.count == 1 ? "只有一张照片，切到取景调整画面" : "拖白色把手调大小，邻格自动补齐"
        case .crop:
            if current.whole { return "整图保留全部内容，框内可能留白" }
            return detail ? "仅放大编辑视图，单指移动照片，双指缩放" : "单指移动照片，双指缩放，长按换位"
        case .spacing: return "间距在画幅内调整，导出比例不变"
        }
    }

    private func coverage(_ plan: CanvasPlan) -> String {
        let tile = plan.tiles[selected]
        let size = CGSize(width: tile.size.width,height: tile.size.height)
        let r = current.photo(draft.sizes[selected], in: size)
        let fraction = min(1,size.width/r.width) * min(1,size.height/r.height)
        return "可见 \(Int((fraction*100).rounded()))%"
    }

    @ViewBuilder private func guides(_ fit: CanvasFit) -> some View {
        if let r = fit.frame(for: selected), panel == .frames || panel == .crop || drag?.location != nil {
            Rectangle().strokeBorder(Color.white, lineWidth: 3)
                .overlay { Rectangle().strokeBorder(Color.pine, lineWidth: 1.5) }
                .frame(width: r.width,height: r.height).position(x: r.midX,y: r.midY)
            if showHandles {
                ForEach(draft.board.seams(at: selected), id: \.edge) { seam in
                    let vertical = seam.edge.vertical
                    let p = seam.edge.point(r)
                    Capsule().fill(.white)
                        .overlay { Capsule().stroke(Color.pine,lineWidth: 1.5) }
                        .shadow(color: .black.opacity(0.35),radius: 2,y: 1)
                        .frame(width: vertical ? 10 : min(32,r.width*0.55),
                               height: vertical ? min(32,r.height*0.55) : 10)
                        .position(p)
                }
            }
            if let seam = drag?.seam, drag?.snapped != nil {
                let vertical = seam.edge.vertical
                let p = seam.edge.point(r)
                Path { path in
                    path.move(to: CGPoint(x: vertical ? p.x : fit.box.minX, y: vertical ? fit.box.minY : p.y))
                    path.addLine(to: CGPoint(x: vertical ? p.x : fit.box.maxX, y: vertical ? fit.box.maxY : p.y))
                }.stroke(Color.yellow, style: .init(lineWidth: 2, dash: [5,3]))
            }
        }
        if let drag, let point = drag.location {
            if let target = drag.swapTarget, let r = fit.frame(for: target) {
                Rectangle().fill(.mint.opacity(0.24)).overlay { Rectangle().strokeBorder(.white,lineWidth: 4) }
                    .frame(width: r.width,height: r.height).position(x: r.midX,y: r.midY)
            }
            Image(uiImage: draft.photos[drag.index].thumbnail).resizable().scaledToFit()
                .frame(width: 78,height: 78).padding(4).background(.white,in: .rect(cornerRadius: 7))
                .shadow(radius: 5).position(x: point.x, y: point.y-52)
        }
    }

    private func controls(_ plan: CanvasPlan) -> some View {
        VStack(spacing: 9) {
            HStack(spacing: 3) {
                ForEach(Panel.allCases, id:\.self) { tab in
                    Button { panel = tab } label: {
                        Label(tab.rawValue,systemImage: tab.icon)
                            .font(.subheadline.weight(.semibold)).labelStyle(.titleAndIcon)
                            .lineLimit(1).minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(tab == panel ? Color.pine.opacity(0.13) : .clear, in: .rect(cornerRadius: 12))
                    }.foregroundStyle(tab == panel ? Color.pine : Color.secondary)
                    .accessibilityIdentifier("tab-\(tab.rawValue)")
                }
            }
            Group {
                switch panel {
                case .layout: layouts
                case .frames: frames
                case .crop: crops
                case .spacing: spacing(plan)
                }
            }.frame(minHeight: options.count > 5 ? 157 : 125)
        }.padding(10)
            .background(Color(uiColor:.secondarySystemGroupedBackground), in: .rect(cornerRadius: 22))
            .fixedSize(horizontal: false, vertical: true)
    }

    private var layouts: some View {
        VStack(spacing: 7) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(BoardRatio.presets, id:\.self) { r in
                        Button { setRatio(r) } label: {
                            Text(r.label).font(.subheadline.weight(.semibold).monospacedDigit())
                                .frame(minWidth: 50, minHeight: 35)
                                .foregroundStyle(ratio == r ? Color.canvas : Color.pine)
                                .background(ratio == r ? Color.pine : Color.pine.opacity(0.07), in: .capsule)
                        }.accessibilityIdentifier("ratio-\(r.label)")
                    }
                    Button("自定") { customRatio = true }.font(.subheadline.bold()).padding(.horizontal, 5)
                        .accessibilityIdentifier("customRatio")
                }
            }.scrollIndicators(.hidden)
            HStack(spacing: 6) {
                ForEach(options.indices.prefix(5), id: \.self) { i in
                    let active = options[i].frames == draft.board.cells
                    Button { setLayout(i) } label: {
                        VStack(spacing: 4) {
                            BoardThumbnail(cells: options[i].frames, ratio: ratio.value)
                                .frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50)
                                .background(active ? Color.pine.opacity(0.10) : .clear, in: .rect(cornerRadius: 9))
                                .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(active ? Color.pine : .secondary.opacity(0.2),lineWidth: 1.5) }
                            Text(options[i].title).font(.caption2.weight(.medium))
                        }
                    }.foregroundStyle(active ? Color.pine : Color.secondary)
                    .accessibilityLabel(options[i].title)
                    .accessibilityIdentifier("layout-\(i)")
                }
            }
            if options.count > 5 {
                HStack(spacing: 6) {
                    ForEach(options.indices.dropFirst(5), id: \.self) { i in
                        let active = options[i].frames == draft.board.cells
                        Button { setLayout(i) } label: {
                            Text(options[i].title).font(.footnote.weight(.semibold))
                                .lineLimit(1).minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .foregroundStyle(active ? Color.canvas : Color.pine)
                                .background(active ? Color.pine : Color.pine.opacity(0.07),in:.rect(cornerRadius:9))
                        }.accessibilityIdentifier("layout-\(i)")
                    }
                }
            }
        }
    }

    private var frames: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Picker("联动方式",selection: $together) {
                    Text("局部").tag(false)
                    Text("整线").tag(true)
                }.pickerStyle(.segmented)
                Button { snap.toggle() } label: {
                    Label("吸附", systemImage: snap ? "checkmark.circle.fill" : "circle")
                        .frame(minWidth: 72,minHeight: 42)
                }.accessibilityValue(snap ? "开启" : "关闭")
            }
            HStack {
                tool("缩小格","minus.rectangle",id:"shrinkCell") { resize(false) }
                tool("放大格","plus.rectangle",id:"growCell") { resize(true) }
                tool("重新等分","rectangle.split.3x3",id:"equalize") { setLayout(0) }
            }.disabled(draft.photos.count < 2)
        }.font(.subheadline.weight(.semibold))
    }

    private var crops: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName:"minus.magnifyingglass")
                Slider(value: Binding(get: { current.whole ? 1 : current.zoom }, set: { value in
                    draft.board.crops[selected].whole = false
                    draft.board.crops[selected].zoom = value
                }),in: 1...4,onEditingChanged: { editing in
                    if editing { sliderStart = draft }
                    else if let prior = sliderStart { record(prior); sliderStart = nil }
                }).accessibilityLabel("框内放大")
                Text(String(format:"%.1f×", current.whole ? 1 : current.zoom))
                    .font(.subheadline.monospacedDigit()).frame(minWidth: 45)
            }
            HStack(spacing: 6) {
                tool(detail ? "全画布" : "放大看",detail ? "arrow.down.right.and.arrow.up.left" : "viewfinder",id:"inspectCell") {
                    isolate.toggle()
                }
                tool("旋转","rotate.right",id:"turnPhoto") { change { $0.board.crops[selected].rotate() } }
                tool(current.whole ? "铺满" : "整图",current.whole ? "arrow.up.left.and.arrow.down.right" : "photo",id:"fitPhoto") {
                    change { $0.board.crops[selected].whole.toggle() }
                }
                let whole = !draft.board.crops.allSatisfy(\.whole)
                tool(whole ? "全部整图" : "全部铺满","square.stack",id:"fitAll") {
                    change { state in
                        for i in state.photos.indices { state.board.crops[i].whole = whole }
                    }
                }
                tool("复位","arrow.counterclockwise",id:"resetPhoto") { change { $0.board.crops[selected] = Framing() } }
            }
        }
    }

    private func spacing(_ plan: CanvasPlan) -> some View {
        VStack(spacing: 6) {
            SpacingControls(options: Binding(get: { draft.options }, set: { value in
                let old = draft
                draft.options = value
                if old.options.gapStyle != value.gapStyle || Date().timeIntervalSince(lastSpacingChange) > 0.35 {
                    record(old)
                }
                lastSpacingChange = Date()
            }), plan: plan)
            HStack {
                Text("底色").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Spacer()
                ForEach(Paper.allCases, id: \.self) { paper in
                    Button { change { $0.options.paper = paper } } label: {
                        Group {
                            if paper == .auto || paper == .clear {
                                Image(systemName: paper == .auto ? "a.circle" : "circle.dashed").font(.title3)
                            } else {
                                Circle().fill(paper.color).overlay { Circle().stroke(.secondary.opacity(0.4)) }.padding(5)
                            }
                        }.frame(width: 32,height: 32)
                        .overlay { Circle().strokeBorder(draft.options.paper == paper ? Color.pine : .clear,lineWidth: 2) }
                    }.accessibilityLabel(paper.rawValue)
                }
            }
        }
    }

    private func tool(_ name: String, _ icon: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.title3)
                Text(name).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
            }.frame(maxWidth: .infinity,minHeight: 61)
                .background(Color.pine.opacity(0.07),in:.rect(cornerRadius: 12))
        }.accessibilityIdentifier(id)
    }
private func record(_ prior: BoardDraft) {
        guard prior.options != draft.options || prior.photos.map(\.id) != draft.photos.map(\.id) else { return }
        undo.append(prior)
        if undo.count > 40 { undo.removeFirst() }
        redo.removeAll()
    }

    private func change(_ edit: (inout BoardDraft) -> Void) {
        let prior = draft
        var state = prior
        edit(&state)
        draft = state
        record(prior)
    }

    private func refreshIdeas() { options = Board.suggestions(draft.oriented, ratio: ratio) }

    private func setRatio(_ r: BoardRatio) {
        guard ratio != r, r.valid else { return }
        let layouts = Board.suggestions(draft.oriented, ratio: r)
        change {
            $0.board.ratio = r
            if !preserve { $0.board.cells = layouts[0].frames }
        }
        options = layouts
    }

    private func setLayout(_ index: Int) {
        change { $0.board.cells = options[index].frames }
    }

    private func resize(_ larger: Bool) {
        change { $0.board.resize(selected, larger: larger, together: together) }
    }

    private func handle(_ p: CGPoint, fit: CanvasFit) -> Board.Seam? {
        guard showHandles, let r = fit.frame(for: selected) else { return nil }
        func distance(_ seam: Board.Seam) -> CGFloat {
            let q = seam.edge.point(r)
            return hypot(q.x-p.x,q.y-p.y)
        }
        let nearest = draft.board.seams(at: selected).min { distance($0) < distance($1) }
        if let nearest, distance(nearest) < 23 { return nearest }
        return nil
    }

    private func interact(_ e: BoardSurface.Event, fit: CanvasFit) {
        let point = CGPoint(x: fit.box.minX+e.point.x, y: fit.box.minY+e.point.y)
        if e.kind == .swap && detail { return }
        if e.kind == .tap {
            if let i = fit.index(at: point,tolerance: 10) {
                selected = i
                if panel != .crop { panel = .frames }
            }
            return
        }
        if e.phase == .began {
            let start = CGPoint(x: point.x-e.delta.width, y: point.y-e.delta.height)
            let seam = e.kind == .move ? handle(start, fit: fit) : nil
            guard let i = seam?.index ?? fit.index(at: start, tolerance: 10),
                  let r = fit.frame(for: i) else { return }
            selected = i
            if e.kind == .swap {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } else if seam == nil {
                panel = .crop
            }
            drag = Drag(start: draft, index: i, rect: r,
                        anchor: CGPoint(x: start.x-r.minX, y: start.y-r.minY),seam: seam)
        }
        guard var gesture = drag else { return }
        if e.phase == .cancelled || e.phase == .failed {
            draft = gesture.start
            drag = nil
            return
        }
        let i = gesture.index
        var state = gesture.start
        if e.kind == .swap {
            let target = fit.index(at: point, tolerance: snap ? 19 : 0)
            let next = target == i ? nil : target
            if let next, next != gesture.swapTarget { UISelectionFeedbackGenerator().selectionChanged() }
            gesture.swapTarget = next
            gesture.location = point
            if e.phase == .ended, let next {
                state.photos.swapAt(i,next)
                state.board.crops.swapAt(i,next)
                selected = next
            }
        } else if let seam = gesture.seam {
            let vertical = seam.edge.vertical
            let span = max(1, vertical ? fit.partitionSize.width : fit.partitionSize.height)
            let delta = vertical ? e.delta.width : e.delta.height
            let mark = state.board.move(seam, by: delta/span, together: together, snap: snap ? 6/span : 0)
            if mark != nil && mark != gesture.snapped { UISelectionFeedbackGenerator().selectionChanged() }
            gesture.snapped = mark
        } else {
            var crop = state.board.crops[i]
            let size = state.photos[i].source.size
            if e.kind == .pinch {
                crop.magnify(e.scale, anchor: gesture.anchor, size: size, frame: gesture.rect.size)
            } else {
                crop.pan(e.delta, size: size, frame: gesture.rect.size)
            }
            state.board.crops[i] = crop
        }
        draft = state
        if e.phase == .ended {
            record(gesture.start)
            drag = nil
        } else {
            drag = gesture
        }
    }
}

private struct BoardThumbnail: View {
    let cells: [CGRect]
    let ratio: Double
    var body: some View {
        Canvas { c, size in
            let width = min(size.width-10, (size.height-12)*ratio), height = width/ratio
            for (i, box) in cells.enumerated() {
                let r = CGRect(x: (size.width-width)*0.5+width*box.minX,
                               y: (size.height-height)*0.5+height*box.minY,
                               width: width*box.width, height: height*box.height)
                let inset = min(0.7, min(r.width, r.height)*0.15)
                let shape = Path(roundedRect: r.insetBy(dx: inset,dy: inset),cornerRadius: 1)
                c.opacity = i%3 == 0 ? 0.9 : 0.63
                c.fill(shape, with: .foreground)
            }
        }
    }
}

private struct RatioSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var w: Int
    @State private var h: Int
    let apply: (BoardRatio) -> Void
    init(initial: BoardRatio, apply: @escaping (BoardRatio) -> Void) {
        _w = State(initialValue: initial.w)
        _h = State(initialValue: initial.h)
        self.apply = apply
    }
    var body: some View {
        let ratio = BoardRatio(w,h)
        NavigationStack {
            Form {
                Stepper("宽  \(w)", value: $w, in: 1...100)
                Stepper("高  \(h)", value: $h, in: 1...100)
                Text("宽高比须在 1:3 和 3:1 之间。换画幅前可以选择保留分格。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .navigationTitle("自定画幅 · \(ratio.label)").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("确定") { apply(ratio); dismiss() }.disabled(!ratio.valid)
                }
            }
        }
    }
}
