import AppKit
import ClasifyCore
import Foundation
import Metal
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-119 PR 2b: the 2D device and the 3D body hand over by angle, within 2° of the front.
@Suite @MainActor struct K3DFadeFramesTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }

    /// Frames for the design check, at 0, 0.5, 1, 1.5, 2 and 3°, Silver and Black, at 2x on
    /// purple (#9b5fd0, as Jason's desktop), composed as `K3DFlipView` shows them: the 3D body
    /// with the 2D device over it at the fade's opacity, and one shadow (the 2D device's own at
    /// rest, else `K3DShadow`). PNGs: `pocket-k3d-fade-<color>-<angle>.png`.

    /// Frames from the real flip off the front, at the times where the 2D device shows at 1,
    /// 0.75, 0.5, 0.25 and 0, with the flip's own pose (its push back included), Silver and
    /// Black, on #9b5fd0. PNGs: `pocket-k3d-flip-<color>-<opacity>.png`.

    /// Card BR.1 (CLA-188), for MATCH: the half turn from Silver to Black on Pick Your Color, at
    /// 0, 45, 85, 95, 135 and 180 degrees of its turn, with its own pose, color and 2D fade.
    /// Past 90° the new color's front shows at the angle − 180°; the back never shows.
    /// PNGs: `pocket-k3d-halfturn-<degrees>.png`.

    /// One frame as `K3DFlipView` composes it, at 2x, 60 pt of purple round the device.
    func frame(_ renderer: K3DRenderer, _ state: AppState, _ shot: CGImage, angle: Double, lift: Double, shown: Double) throws -> Data {
        let black = state.deviceColor == .black
        let size = PocketSkin.size, m: CGFloat = 60
        let room = CGSize(width: size.width + 2 * m, height: size.height + 2 * m)
        let pose = K3DPose(angle: angle, lift: lift, black: black)
        let bytes = try #require(renderer.image(pose, screen: shot, size: room, scale: 2))
        let body = try #require(Self.image(bytes, Int(room.width) * 2, Int(room.height) * 2))
        let view = ZStack {
            Color(hex: 0x9b5fd0)
            K3DShadow(angle: angle, lift: lift, black: black)  // CLA-299 step 2: always the 3D shadow
            Image(decorative: body, scale: 2)
            PocketSkin(state: state, interactive: false)
                .environment(\.pocketDropShadow, false)
                .compositingGroup()
                .opacity(shown)
        }
        .frame(width: room.width, height: room.height)
        let image = ImageRenderer(content: view)
        image.scale = 2
        return try #require(image.cgImage.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) })
    }

    /// A color spin starts from the 2D device in the old color: the 3D body, still the old
    /// color, shows the old color's picture (`oldScreen`), not the new one's.

    /// The 2D layer fades out over the start of the take-apart, from `ex` 0 to 0.05.

    static func image(_ bytes: [UInt8], _ w: Int, _ h: Int) -> CGImage? {
        var copy = bytes
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        return copy.withUnsafeMutableBytes { buffer in
            CGContext(
                data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)?.makeImage()
        }
    }
}
