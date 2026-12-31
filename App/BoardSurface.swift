import SwiftUI

/// Only the editing canvas intercepts these gestures. The studio still uses
/// tap for inspection and long press for swapping.
struct BoardSurface: UIViewRepresentable {
    enum Kind { case tap, move, pinch, swap }
    struct Event {
        let kind: Kind
        let phase: UIGestureRecognizer.State
        let point: CGPoint
        var delta: CGSize = .zero
        var scale: CGFloat = 1
    }
    let allowSwap: (CGPoint) -> Bool
    let track: (Event) -> Void
    func makeUIView(context: Context) -> Surface { Surface() }
    func updateUIView(_ view: Surface, context: Context) {
        view.track = track
        view.allowSwap = allowSwap
    }

    final class Surface: UIView {
        var track: ((Event) -> Void)?
        var allowSwap: ((CGPoint) -> Bool)?
        override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            if gestureRecognizer is UILongPressGestureRecognizer {
                return allowSwap?(gestureRecognizer.location(in: self)) ?? true
            }
            return true
        }
        init() {
            super.init(frame: .zero)
            isAccessibilityElement = true
            accessibilityIdentifier = "boardSurface"
            accessibilityLabel = "拼图画布"
            accessibilityHint = "点选照片，拖动白色把手调分格。双指缩放照片，长按换位。"
            let pan = UIPanGestureRecognizer(target: self, action: #selector(trackPan(_:)))
            pan.maximumNumberOfTouches = 1
            let tap = UITapGestureRecognizer(target: self, action: #selector(tap(_:)))
            let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinch(_:)))
            let hold = UILongPressGestureRecognizer(target: self, action: #selector(swap(_:)))
            hold.minimumPressDuration = 0.32
            hold.allowableMovement = 9
            tap.require(toFail: hold)
            [tap, pan, pinch, hold].forEach(addGestureRecognizer)
        }
        required init?(coder: NSCoder) { nil }
        @objc private func tap(_ g: UITapGestureRecognizer) {
            track?(.init(kind: .tap, phase: g.state, point: g.location(in: self)))
        }
        @objc private func trackPan(_ g: UIPanGestureRecognizer) {
            let translation = g.translation(in: self)
            track?(.init(kind: .move, phase: g.state, point: g.location(in: self),
                         delta: .init(width: translation.x, height: translation.y)))
        }
        @objc private func pinch(_ g: UIPinchGestureRecognizer) {
            track?(.init(kind: .pinch, phase: g.state, point: g.location(in: self), scale: g.scale))
        }
        @objc private func swap(_ g: UILongPressGestureRecognizer) {
            track?(.init(kind: .swap, phase: g.state, point: g.location(in: self)))
        }
    }
}
