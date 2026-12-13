import ClasifyCore
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// CLA-239 (diagnostic, log only): a still finger's press reaches the click wheel's drag only
/// at let go, or about 0.7 s later. This finds where the touch waits. A passive recognizer on
/// the window gets each touch when UIKit routes it, before any other recognizer can hold it,
/// and logs it with its age and place. "touch began" on time and "wheel down" late: a
/// recognizer in the window holds the touch. Both late: the hold is before the app. (Build 29
/// showed the first; its once-per-run recognizer list is gone. The wheel's look now comes from
/// UIKit's touches: `TouchCatcher`.)
/// It never recognizes and fails at once, so it holds and cancels nothing.
struct PhoneTouchProbe: UIViewRepresentable {
    func makeUIView(context: Context) -> TouchProbeHost { TouchProbeHost() }
    func updateUIView(_ view: TouchProbeHost, context: Context) {}
}

/// Puts the probe on the window this view is in.
final class TouchProbeHost: UIView {
    private let probe = TouchProbe()

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard probe.view !== window else { return }
        probe.view?.removeGestureRecognizer(probe)
        window?.addGestureRecognizer(probe)
    }
}

final class TouchProbe: UIGestureRecognizer, UIGestureRecognizerDelegate {
    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        let now = ProcessInfo.processInfo.systemUptime
        for touch in touches {
            PlayLog.shared.add("touch began y \(Int(touch.location(in: view).y)) pt, event "
                + "\(Int((now - touch.timestamp) * 1000)) ms old")
        }
        state = .failed  // never recognizes: the other recognizers and the views go on as before
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
