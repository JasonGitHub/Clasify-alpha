#if os(iOS)  // CLA-239: iPhone only
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// CLA-239 (Jason OK 10:27 JST 12-13): the click wheel's touch-down and lift, straight from UIKit.
/// On the phone a recognizer in the window holds a still finger's touch from SwiftUI's drag until
/// the finger lifts or holds about 0.6 s (the build 29 log: "touch began" 20-46 ms old, the drag's
/// first change at lift). A passive recognizer on the window gets each touch as it comes, as the
/// probe did. It sends `down` for the first touch that begins in this view's circle and `up` when
/// that touch ends. It never recognizes, so it holds, delays and cancels nothing, and the drag
/// still makes the turns and the actions.
struct TouchCatcher: UIViewRepresentable {
    let down: @MainActor (CGPoint) -> Void
    let up: @MainActor () -> Void

    func makeUIView(context: Context) -> TouchCatcherView { TouchCatcherView() }

    func updateUIView(_ view: TouchCatcherView, context: Context) {
        view.watcher.down = down
        view.watcher.up = up
    }

    static func dismantleUIView(_ view: TouchCatcherView, coordinator: ()) {
        view.watcher.view?.removeGestureRecognizer(view.watcher)
    }
}

/// The area that counts, behind the wheel. It takes no touches itself, so the wheel's drag
/// gets them as before. It puts the watcher on its window.
final class TouchCatcherView: UIView {
    let watcher = TouchWatcher()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        watcher.area = self
    }

    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard watcher.view !== window else { return }
        watcher.view?.removeGestureRecognizer(watcher)
        window?.addGestureRecognizer(watcher)
    }
}

final class TouchWatcher: UIGestureRecognizer, UIGestureRecognizerDelegate {
    weak var area: UIView?
    var down: (@MainActor (CGPoint) -> Void)?
    var up: (@MainActor () -> Void)?
    /// The touch that began in the area, until it ends.
    private weak var finger: UITouch?

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard finger == nil, let area, area.window != nil, !area.isHidden else { return }
        let r = min(area.bounds.width, area.bounds.height) / 2
        for touch in touches {
            let p = touch.location(in: area)
            guard hypot(p.x - area.bounds.midX, p.y - area.bounds.midY) <= r else { continue }
            finger = touch
            down?(p)
            return
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches, event) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches, event) }

    private func lift(_ touches: Set<UITouch>, _ event: UIEvent) {
        if let finger, touches.contains(finger) {
            self.finger = nil
            up?()
        }
        // All fingers are off: end this touch sequence, so the next one starts fresh.
        if event.allTouches?.allSatisfy({ $0.phase == .ended || $0.phase == .cancelled }) ?? true { state = .failed }
    }

    override func reset() {
        super.reset()
        if finger != nil {
            finger = nil
            up?()
        }
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
#endif
