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
    @Test func theLargestBoxHoldsEveryBody() {
        #expect(K3DRoom.largest == CGSize(width: 388, height: 613))
        for body in [K3DBody.classic] + K3DBody.NanoColor.allCases.map({ K3DBody.nano($0) }) {
            #expect(body.size.width <= K3DRoom.largest.width && body.size.height <= K3DRoom.largest.height)
        }
    }

    /// The view's size and the body's center in it are the same for every body: laid round the
    /// live body with the rest of the largest box split evenly, as `K3DFlipView.body3D` lays it.
    @Test func everyBodyGetsTheSameSizeAndCenter() {
        let metal = K3DRoom.metal(Self.maxMargin)
        #expect(metal.size == CGSize(width: 250 + 388 + 250, height: 205 + 613 + 200))
        #expect(metal.center == CGPoint(x: 250 + 194, y: 205 + 306.5))
        for body in [K3DBody.classic, K3DBody.nano] {
            let dx = (K3DRoom.largest.width - body.size.width) / 2, dy = (K3DRoom.largest.height - body.size.height) / 2
            let left = Self.maxMargin.leading + dx, top = Self.maxMargin.top + dy
            let size = CGSize(
                width: left + body.size.width + Self.maxMargin.trailing + dx, height: top + body.size.height + Self.maxMargin.bottom + dy)
            #expect(size == metal.size, "\(body.front)")
            #expect(CGPoint(x: left + body.size.width / 2, y: top + body.size.height / 2) == metal.center, "\(body.front)")
        }
    }

    /// #577 (Codex): a pixel-rounded size fits, so the body report that opens the hand-over gate
    /// comes at once; a size far off (before the first layout) does not.
    @Test func aPixelRoundedSizeFits() {
        let size = K3DRoom.metal(Self.maxMargin).size
        #expect(K3DLayerView.fits(CGSize(width: size.width + 0.5, height: size.height - 1), size))
        #expect(!K3DLayerView.fits(.zero, size))
    }
}
