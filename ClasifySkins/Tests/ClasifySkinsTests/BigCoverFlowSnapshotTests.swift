import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #828 (Jason 11:31 and 11:37 JST 12-14): the iPhone's bigger Cover Flow, 161.3 unit covers at
/// 24.3, and one reflection for it and Now Playing: 54.5 / 150 of the side, 0.35 to 0. Pictures for Designer 2's MATCH at the SE and the Pro Max:
/// `phone-<phone>-big-flow-<screen>.png` (the strip, the big letter, the song panel, Now Playing) and
/// `phone-big-flow-leap-frames.png` (the flight to Now Playing at 0, 0.5 and 1).
extension PocketSnapshotTests {
    /// The point of the phone's picture at `x`, `y` units in the list, under the 19 unit title bar.
    func listPoint(_ phone: Phone, x: CGFloat, y: CGFloat) -> (x: Int, y: Int) {
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        return (Int(look.screen.minX + x * look.scale), Int(look.screen.minY + (19 + y) * look.scale))
    }

    /// The phone's library with its albums only in Cover Flow: Clouds, the third, is red.
    func flowLibrary() -> AppState {
        var s = phoneLibrary()
        s.library.removeAll { $0.id.hasPrefix("spotify:playlist:") }
        return s
    }

}
