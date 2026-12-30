import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-248 (Jason 13:57 JST 12-13, iPhone only): the iPhone's ring presses in 4 quarters; the
/// Mac keeps the mockup's label rectangles.
@Suite @MainActor struct WheelPressAreasTests {
    static let side: CGFloat = 308, button = side * PhoneLook.buttonShare / 2, mid = side / 2

    /// A point at `degrees` (y down, clockwise from 3 o'clock) and `radius` from the middle.
    static func point(_ degrees: Double, _ radius: CGFloat) -> CGPoint {
        let a = degrees * .pi / 180
        return CGPoint(x: mid + radius * cos(a), y: mid + radius * sin(a))
    }

    static func quarters(_ point: CGPoint) -> ClickWheel.Zone? {
        ClickWheel.zone(at: point, size: side, centerRadius: button, areas: .quarters)
    }


    /// A diagonal belongs to the quarter that starts there, going clockwise.


    /// The Mac's wheel keeps the mockup's rectangles: the ring between them presses nothing.

    /// A finger that comes down in a quarter and turns past `clickSlop` turns: no press.
}

/// CLA-248: a debug picture of the iPhone wheel's 4 press quarters (and the center) over the Pro
/// Max's 308 point wheel, for Designer 2's MATCH (`wheel-press-areas.png` in `SNAPSHOT_DIR`).
/// A picture test only: the app draws no zones.
extension PocketSnapshotTests {
}
