import SwiftUI

/// One side of the screen slide. `side` 1 is the incoming screen before it slides in, -1 the
/// outgoing screen after it slides out, and 0 a screen in place.
/// It reads the direction from the environment, not from its own value: a removed screen keeps
/// the transition of its last update, which has the direction of the push that showed it.
struct Push: ViewModifier {
    let side: Double
    @Environment(\.navForward) private var forward

    /// The offset as a part of the width: on a push forward, the new screen comes from the
    /// right (+1) and the old one goes to the left (-1). A way back is the mirror.
    static func offset(side: Double, forward: Bool) -> Double { forward ? side : -side }

    func body(content: Content) -> some View {
        let part = Self.offset(side: side, forward: forward)
        content.visualEffect { view, proxy in view.offset(x: part * proxy.size.width) }
    }
}

/// `Push`'s offset for a move on the phone's clock (CLA-439). A press during a slide puts two of them
/// on the middle screen: its way in and its way out. Two `visualEffect` offsets, one in the other, did
/// not add up on the glass (Mac run of f77fd523: each offset right, their sum up to 13 points off), so
/// two lists lay over each other or apart. Two of these add up.
struct PushOffset: GeometryEffect {
    /// The offset as a part of the width (`Push.offset`).
    let part: Double

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: part * size.width, y: 0))
    }
}

private struct NavForwardKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// True when the last screen change opened a screen, false on a way back.
    var navForward: Bool {
        get { self[NavForwardKey.self] }
        set { self[NavForwardKey.self] = newValue }
    }
}

/// A screen push's time and curve (a CSS cubic-bezier: x1, y1, x2, y2), from `PocketMeasures`.
struct PushTiming: Equatable, Sendable {
    var time: Double
    var curve: [Double]

    /// The mockup's: 0.22 s on (0.2, 0.7, 0.3, 1). The Mac.
    static let mac = PushTiming(time: 0.22, curve: [0.2, 0.7, 0.3, 1])
    /// Version 2 "Softer start" (Jason "Okay, let's do it." 15:45 JST 12-18): 0.28 s on
    /// (0.3, 0.6, 0.3, 1). The biggest jump per 60 Hz frame on a Pro Max is about 54 points
    /// (101 before), as the doors. The phone.
    static let phone = PushTiming(time: 0.28, curve: [0.3, 0.6, 0.3, 1])

    var animation: Animation { .timingCurve(curve[0], curve[1], curve[2], curve[3], duration: time) }

    /// The part of the way done `t` seconds in, 0...1, as the curve gives it: finds the curve
    /// point with x = t / time by bisection and returns its y. For tests and pictures.
    func progress(at t: Double) -> Double {
        let x = min(max(t / time, 0), 1)
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        func bezier(_ s: Double, _ a: Double, _ b: Double) -> Double {
            3 * (1 - s) * (1 - s) * s * a + 3 * (1 - s) * s * s * b + s * s * s
        }
        var low = 0.0, high = 1.0
        for _ in 0..<50 {
            let mid = (low + high) / 2
            if bezier(mid, curve[0], curve[2]) < x { low = mid } else { high = mid }
        }
        return bezier((low + high) / 2, curve[1], curve[3])
    }
}
