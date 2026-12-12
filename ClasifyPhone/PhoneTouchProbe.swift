import ClasifyCore
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// CLA-239 (diagnostic, log only): a still finger's press reaches the click wheel's drag only
/// at let go, or about 0.7 s later. This finds where the touch waits. A passive recognizer on
/// the window gets each touch when UIKit routes it, before any other recognizer can hold it,
/// and logs it with its age and place. Once per run it also lists the recognizers on the
/// touched view's chain. "touch began" on time and "wheel down" late: a recognizer in the
/// window holds the touch (the list names it). Both late: the hold is before the app.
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
    private var listed = false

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
        if !listed, let touch = touches.first {
            listed = true
            list(from: touch.view)
        }
        state = .failed  // never recognizes: the other recognizers and the views go on as before
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    /// The recognizers from the touched view up to the window, at most 40 lines.
    private func list(from hit: UIView?) {
        PlayLog.shared.add("touch view \(hit.map { "\(type(of: $0))" } ?? "none")")
        var lines = 0
        var next = hit
        while let view = next, lines < 40 {
            for r in view.gestureRecognizers ?? [] where r !== self && lines < 40 {
                lines += 1
                PlayLog.shared.add("recognizer \(type(of: r)) on \(type(of: view)): delaysBegan \(r.delaysTouchesBegan), "
                    + "cancels \(r.cancelsTouchesInView), enabled \(r.isEnabled)")
            }
            next = view.superview
        }
    }
}
