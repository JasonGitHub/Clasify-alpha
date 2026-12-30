import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-407 (Jason 23:12 JST 12-26; Designer 3's dark-mode-build-spec.md, "Access is off"): the
/// iPhone's front screen is the full "Can't reach Apple Music" message with a grey button.
/// Pictures for the MATCH at 3x: `access-off-<phone>-<white or dark>.png`.
extension PocketSnapshotTests {
    /// The phone after a "Don't Allow": signed out, so no song plays.
    func accessOffPhone() -> AppState {
        darkModePhone {
            $0.signedIn = false; $0.current = nil; $0.isPlaying = false
            $0.battery = Battery(level: 0.8, charging: false, onPower: false)
            $0.stack = [Frame(screen: .accessOff)]
        }
    }

    func drawn(_ view: some View, scale: CGFloat) throws -> CGImage {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        return try #require(renderer.cgImage)
    }

    /// The mark, its reflection and the line are the built ones: with the button the same pixels sit
    /// 26 points higher, half of the button's 22 + 30.

    /// The button by the spec's numbers, on each look's glass: 30 high, 18 at each side, bold 12.

    /// On the phone: the line reads in both looks, the button is where the centered group puts it,
    /// and the title bar's right end (battery, no play mark) is that of the "Can't reach" screen.
}

extension InnerStatesTests {
    /// CLA-407 changes the front screen only. The Duo's inner screen shows `InnerMessageLook` with
    /// its own words (not `Labels`): the whole picture is that view on the neutral background, so
    /// the front's cloud, grey button or title bar can never show there.
}
