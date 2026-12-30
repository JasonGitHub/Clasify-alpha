import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-196 (Jason 12-03): with `body.on`, the device draws the Body setting's body in its color.
/// The nano is the picture of build 552's test switch (gone now), and with the flag off the
/// classic draws as before. PNGs: the main menu on nano colors, and About on the green nano.
@Suite @MainActor struct BodySkinTests {
    /// The device at 2x, with the state as given.
    func shot(_ state: AppState) throws -> CGImage {
        let skin = PocketSkin(state: state, interactive: false).environment(\.animationTime, 0)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = 2
        return try #require(renderer.cgImage)
    }

    func bytes(_ image: CGImage) -> [UInt8] { K3DNanoMatchTests.bgra(image) }

    /// The main menu, with the flag, body and color as given.
    func menu(flag: Bool, body: DeviceBody, color: DeviceColor) -> AppState {
        var s = AppState.silver
        s.stack = [Frame(screen: .main)]
        s.bodyOn = flag; s.body = body; s.nanoColor = color
        return s
    }



    /// The screen fills the drawn body's LCD: 224 on the nano, so About's 205 pt view and its
    /// thumb are as in 552.

    /// CLA-196 (CTO 12-03): Pick Your myPod has the color step's layout and words. The device
    /// is the selected row's body. PNGs: the step with the classic and with the nano selected.

}
