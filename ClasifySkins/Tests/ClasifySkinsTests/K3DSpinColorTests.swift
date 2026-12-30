import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-119 (build 269: the centre black, or white, as a color spin started): during a spin the
/// 2D device shows the old color, exactly, though the state already has the new one. Both ways.
/// (The fix itself is that the spin starts in the same update as the color step, in the app's
/// `K3DSpikeSkin`; this checks the frame that update draws.)
@Suite @MainActor struct K3DSpinColorTests {
    func picture(_ color: DeviceColor, spinOld: Bool?) throws -> [UInt8] {
        var state = AppState.silver
        state.deviceColor = color
        let image = try #require(K3DSpike.snapshot(state, wheel: WheelLook(), color: spinOld.map { $0 ? .black : .silver }))
        return try #require(K3DTextures.picture(image))
    }

}
