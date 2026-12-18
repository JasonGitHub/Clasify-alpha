import SwiftUI
import UIKit

/// Move-120 (log only, a test build): a 1 x 1 clear UIKit view that rides inside the moving
/// screen (`EnvironmentValues.moveMarker`). On each display link tick during a screen move the
/// app reads where it is DRAWN (its presentation layer, in the window), so the move line can say
/// how many of the link's ticks showed a new place: the screen's real frame rate for the move,
/// next to the frames the probe counts. It draws nothing, takes no touch and is not in the
/// accessibility tree.
final class MoveMarkerView: UIView {
    /// The newest marker: the screen that slid in last.
    @MainActor static weak var newest: MoveMarkerView?
}

extension UIView {
    /// Move-120: the drawn place in the window, from the presentation layers (nil: not on screen).
    func drawnPlace() -> CGPoint? {
        guard let window else { return nil }
        let own = layer.presentation() ?? layer
        let top = window.layer.presentation() ?? window.layer
        return own.convert(CGPoint.zero, to: top)
    }
}

struct MoveMarker: UIViewRepresentable {
    func makeUIView(context: Context) -> MoveMarkerView {
        let view = MoveMarkerView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        MoveMarkerView.newest = view
        return view
    }

    func updateUIView(_ view: MoveMarkerView, context: Context) {}
}

/// Move-120 probe (plan 2, S2/S3; log only): during a C move the app's own display link moves
/// this clear 1 x 1 view on by 1 pt on each tick (`MoveClock`), through SwiftUI state with no
/// animation. The app reads its drawn place at the next tick: if it moves on about every tick
/// while the SwiftUI-animated screen moves on every second one, the app can draw at 120 and
/// SwiftUI's animation clock holds 60; if it also moves on every second tick, the app as a whole
/// gets 60. It draws nothing, takes no touch and is not in the accessibility tree.
final class ClockMarkerView: UIView {
    @MainActor static weak var current: ClockMarkerView?
}

/// Move-120 probe: the step our display link sets during a C move. The marker sits at x = step
/// mod 64 pt (Codex on #1043: with only 0 and 1, two steps that SwiftUI joins into one update
/// would leave it in place, and a 60 Hz update path would read as none).
@MainActor @Observable final class MoveClock {
    static let shared = MoveClock()
    var step = 0
}

struct ClockMarker: View {
    var body: some View {
        ClockMarkerRepresentable()
            .frame(width: 1, height: 1)
            .offset(x: CGFloat(MoveClock.shared.step % 64))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct ClockMarkerRepresentable: UIViewRepresentable {
    func makeUIView(context: Context) -> ClockMarkerView {
        let view = ClockMarkerView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        ClockMarkerView.current = view
        return view
    }

    func updateUIView(_ view: ClockMarkerView, context: Context) {}
}
