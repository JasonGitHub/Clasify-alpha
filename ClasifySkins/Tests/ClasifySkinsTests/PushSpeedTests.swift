import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// iPhone screen push, version 2 "Softer start" (Jason "Okay, let's do it." 15:45 JST 12-18;
/// spec `design-review/iphone-cx/push-speed/push-speed-build-spec.md`): 0.28 s on
/// cubic-bezier(0.3, 0.6, 0.3, 1). The Mac keeps 0.22 s on (0.2, 0.7, 0.3, 1).
@Suite struct PushSpeedTests {


    /// The old screen stays until the slide ends: the wait follows the push's own time.

    /// The 120 Hz request's cap (CLA-364) follows the push's time.

    /// The curve: 0 at the start, 1 at the end, never back, and the spec's biggest jump per
    /// 60 Hz frame on the Pro Max's 391 point screen: about 54 points (101 today).
}

/// Designer 2's MATCH pictures: one push forward (main menu -> Playlists) at each 60 Hz frame,
/// at real size (1x and 3x, Pro Max screen), drawn from the curve: the old screen at
/// -p x width, the new one at (1 - p) x width.
@Suite @MainActor struct PushSpeedPictures {
    static let width: CGFloat = 391.2

    func screen(_ state: AppState, scale: CGFloat) throws -> CGImage {
        let view = PocketScreen(state: state, bezel: false)
            .environment(\.pocketMeasures, .phone)
            .environment(\.animationTime, 1000)
            .scaleEffect(Self.width / Pocket.screenWidth, anchor: .topLeading)
            .frame(width: Self.width, height: PocketMeasures.phone.screenHeight * Self.width / Pocket.screenWidth, alignment: .topLeading)
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        return try #require(renderer.cgImage)
    }

}
