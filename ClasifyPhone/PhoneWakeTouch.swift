import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// CLA-226: Keep Screen On. Tells the model when a finger comes down anywhere in the window and
/// when the last one lifts, before the wheel and the screen get the touch, so the touch that
/// lights the dark screen can do nothing else. A passive recognizer on the window, as
/// `PhoneTouchProbe`: it never recognizes, so it holds, delays and cancels nothing.
struct PhoneWakeTouch: UIViewRepresentable {
    let began: @MainActor () -> Void
    let ended: @MainActor () -> Void

    func makeUIView(context: Context) -> WakeTouchHost { WakeTouchHost() }
    func updateUIView(_ view: WakeTouchHost, context: Context) {
        view.recognizer.began = began
        view.recognizer.ended = ended
    }
}

/// Puts the recognizer on the window this view is in.
final class WakeTouchHost: UIView {
    let recognizer = WakeTouchRecognizer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard recognizer.view !== window else { return }
        recognizer.view?.removeGestureRecognizer(recognizer)
        window?.addGestureRecognizer(recognizer)
    }
}

final class WakeTouchRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    var began: (@MainActor () -> Void)?
    var ended: (@MainActor () -> Void)?
    private var down = 0

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if down == 0 { began?() }
        down += touches.count
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }

    private func lift(_ touches: Set<UITouch>) {
        down = max(down - touches.count, 0)
        guard down == 0 else { return }
        ended?()
        state = .failed  // never recognizes; UIKit resets it for the next touch
    }

    override func reset() {
        super.reset()
        down = 0
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
