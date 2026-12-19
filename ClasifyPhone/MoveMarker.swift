import SwiftUI
import UIKit

/// Move-120 (log only): a 1 x 1 clear UIKit view that rides inside each screen's content
/// and title bar (`EnvironmentValues.moveMarker`): with the sliding screens and, in the doors,
/// with the pane's door and the title bar. On each display link tick during a screen move the app reads where the markers are
/// DRAWN (their presentation layers, in the window); a tick at which one of them is at a new place
/// is a drawn step, so the move line can say how many of the link's ticks showed a new place. It
/// draws nothing, takes no touch and is not in the accessibility tree.
final class MoveMarkerView: UIView {
    /// The markers on screen now (a screen that stays still has one too; it never moves, so it
    /// adds no step).
    @MainActor static let all = NSHashTable<MoveMarkerView>.weakObjects()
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
        MoveMarkerView.all.add(view)
        return view
    }

    func updateUIView(_ view: MoveMarkerView, context: Context) {}
}
