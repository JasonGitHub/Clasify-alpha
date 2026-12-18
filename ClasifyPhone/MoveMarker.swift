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

    /// The drawn place in the window, from the presentation layers (nil: not on screen).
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
