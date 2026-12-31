import SwiftUI

/// One projection is used for the preview, hit testing and the two swap indicators.
struct InteractiveCanvas: View {
    @ObservedObject var model: Workspace
    let plan: CanvasPlan
    var expand: (() -> Void)?
    @State private var drag: Drag?
    @State private var feedback = UISelectionFeedbackGenerator()

    private struct Drag {
        let source: Int
        var target: Int?
        var location: CGPoint
    }

    var body: some View {
        GeometryReader { proxy in
            let fit = CanvasFit(plan: plan, viewport: proxy.size)
            ZStack {
                Composition(photos: model.photos, plan: plan, paper: model.options.background)
                    .allowsHitTesting(false)
                TouchSurface(expand: expand) { phase, p in
                    update(phase, point: p, fit: fit)
                }
                if let drag, model.photos.indices.contains(drag.source) {
                    highlight(drag, fit: fit, viewport: proxy.size)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .onChange(of: proxy.size) { _, _ in drag = nil }
            .onChange(of: model.photos.count) { _, _ in drag = nil }
        }
    }

    private func update(_ phase: UIGestureRecognizer.State, point: CGPoint, fit: CanvasFit) {
        guard model.photos.count > 1 else { return }
        let target = fit.index(at: point, tolerance: model.snap ? 22 : 0)
        switch phase {
        case .began:
            guard let index = fit.index(at: point, tolerance: 0) else { return }
            drag = Drag(source: index, target: nil, location: point)
            feedback.prepare()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .changed:
            guard var current = drag else { return }
            let destination = target == current.source ? nil : target
            if destination != current.target && destination != nil {
                feedback.selectionChanged()
                feedback.prepare()
            }
            current.location = point
            current.target = destination
            drag = current
        case .ended:
            defer { drag = nil }
            guard let from = drag?.source, let to = target, from != to,
                  model.photos.indices.contains(from), model.photos.indices.contains(to) else { return }
            model.photos.swapAt(from, to)
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        default:
            drag = nil
        }
    }

    @ViewBuilder private func highlight(_ drag: Drag, fit: CanvasFit, viewport: CGSize) -> some View {
        ZStack {
            if model.options.arrangement.isPoster {
                if let shape = fit.outline(for: drag.source) {
                    Path(shape).fill(.black.opacity(0.35))
                    Path(shape).stroke(.white, style: StrokeStyle(lineWidth: 2, dash: [5,4]))
                }
                if let target = drag.target, let shape = fit.outline(for: target) {
                    Path(shape).fill(.mint.opacity(0.24))
                    Path(shape).stroke(.white, lineWidth: 5)
                    Path(shape).stroke(.teal, lineWidth: 3)
                }
            } else if let source = fit.frame(for: drag.source) {
                Rectangle().fill(.black.opacity(0.36))
                    .overlay { Rectangle().strokeBorder(.white, style: StrokeStyle(lineWidth: 2, dash: [5, 4])) }
                    .frame(width: source.width, height: source.height)
                    .position(x: source.midX, y: source.midY)
            }
            if !model.options.arrangement.isPoster, let target = drag.target, let box = fit.frame(for: target) {
                Rectangle().fill(.mint.opacity(0.24))
                    .overlay { Rectangle().strokeBorder(.white, lineWidth: 5) }
                    .overlay { Rectangle().strokeBorder(.teal, lineWidth: 3) }
                    .overlay {
                        Image(systemName: "arrow.left.arrow.right").font(.headline.bold())
                            .foregroundStyle(.white).padding(9).background(.black.opacity(0.7), in: .circle)
                    }
                    .frame(width: box.width, height: box.height)
                    .position(x: box.midX, y: box.midY)
                    .animation(.snappy(duration: 0.13), value: target)
            }
            Image(uiImage: model.photos[drag.source].thumbnail).resizable().scaledToFit()
                .frame(width: 74, height: 78)
                .padding(4).background(.white, in: .rect(cornerRadius: 6))
                .shadow(color: .black.opacity(0.26), radius: 8, y: 5)
                .rotationEffect(.degrees(-4))
                .position(x: min(max(38, drag.location.x), max(38, viewport.width - 38)),
                          y: drag.location.y - 58)
        }
    }
}

private struct TouchSurface: UIViewRepresentable {
    let expand: (() -> Void)?
    let track: (UIGestureRecognizer.State, CGPoint) -> Void
    func makeUIView(context: Context) -> Surface { Surface() }
    func updateUIView(_ view: Surface, context: Context) {
        view.expand = expand
        view.track = track
        view.isAccessibilityElement = true
        if expand == nil {
            view.accessibilityLabel = "拼图全屏预览"
            view.accessibilityIdentifier = "inspectorImage"
            view.accessibilityTraits = .image
        }
    }

    final class Surface: UIView {
        var expand: (() -> Void)?
        var track: ((UIGestureRecognizer.State, CGPoint) -> Void)?

        init() {
            super.init(frame: .zero)
            backgroundColor = .clear
            accessibilityTraits = .button
            accessibilityLabel = "放大预览"
            accessibilityHint = "长按图片后拖到另一张上交换，也可使用排序列表。"
            let hold = UILongPressGestureRecognizer(target: self, action: #selector(handleHold(_:)))
            hold.minimumPressDuration = 0.22
            hold.allowableMovement = 15
            let tap = UITapGestureRecognizer(target: self, action: #selector(open))
            tap.require(toFail: hold)
            addGestureRecognizer(hold)
            addGestureRecognizer(tap)
        }
        required init?(coder: NSCoder) { nil }
        @objc func open() { expand?() }
        override func accessibilityActivate() -> Bool { open(); return true }
        @objc func handleHold(_ gesture: UILongPressGestureRecognizer) {
            track?(gesture.state, gesture.location(in: self))
        }
    }
}
