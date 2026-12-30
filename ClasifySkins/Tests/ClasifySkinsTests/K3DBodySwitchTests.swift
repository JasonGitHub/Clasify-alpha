import ClasifyCore
import CoreGraphics
import Metal
import Testing

@testable import ClasifySkins

/// CLA-196 (CTO 12-03): the Body setting switches the 3D body live. The tint is a uniform, so one
/// nano renderer draws all 6 colors, and the picture is the one the constant tint drew.
@Suite @MainActor struct K3DBodySwitchTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }

    /// The largest difference of any channel between two frames.
    func worst(_ a: [UInt8], _ b: [UInt8]) -> Int {
        PixelDiff.worst(a, b)
    }

    /// The tint as a uniform draws what the tint as a constant in the source drew: every nano
    /// color and the classic, at rest with the 2D picture, turned, and on the back.

    /// The silver nano's renderer, with a color's tint in the pose, draws that color's nano.

    /// The body drawn and the device's size follow the state: the classic with the flag off.

    /// The 2D layer's color test: only the Black nano is Black, not the dark red one.
}

/// CLA-196 (CTO 12-03): a color spin on the nano shows the old color, its tint and its picture,
/// to 90°, then the new color, as the classic's spin does. Pink to blue, Black to Red and
/// Silver to Black on the nano, and the classic's Silver to Black.
@Suite @MainActor struct K3DNanoSpinTests {
    nonisolated static var hasMetal: Bool { MTLCreateSystemDefaultDevice() != nil }

    /// The 2D device in a color, at 2x: the classic, or the nano with the Body setting.
    func shot(_ color: DeviceColor, nano: Bool) throws -> CGImage {
        var s = AppState.silver
        s.stack = [Frame(screen: .main)]  // the same screen in both colors: only the body differs
        if nano { (s.bodyOn, s.body, s.nanoColor) = (true, .nano, color) } else { s.deviceColor = color }
        return try #require(K3DSpike.snapshot(s, time: 0, wheel: WheelLook()))
    }

}
