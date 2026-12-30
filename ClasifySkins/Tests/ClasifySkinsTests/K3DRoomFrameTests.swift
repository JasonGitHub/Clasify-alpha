import AppKit
import Foundation
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-138 (build 330: a second, flat device front showed 190 pt right and 124 pt down for one
/// frame) and CLA-299 (option B, step 1): the Metal view has one size and one body center, for
/// every body and every room, so no frame is ever drawn for a size the view does not have.
@MainActor struct K3DRoomFrameTests {
    /// The app's `DeviceWindow.margin` plus all of `K3DRoom.extra`: the most margin the window gets.
    static let maxMargin = EdgeInsets(
        top: 5 + K3DRoom.extra.top, leading: 60 + K3DRoom.extra.leading,
        bottom: 90 + K3DRoom.extra.bottom, trailing: 60 + K3DRoom.extra.trailing)

    /// The largest box takes the widest body (the Nano, 388) and the tallest (the Classic, 613).

    /// The view's size and the body's center in it are the same for every body: laid round the
    /// live body with the rest of the largest box split evenly, as `K3DFlipView.body3D` lays it.

    /// #577 (Codex): a pixel-rounded size fits, so the body report that opens the hand-over gate
    /// comes at once; a size far off (before the first layout) does not.
}
