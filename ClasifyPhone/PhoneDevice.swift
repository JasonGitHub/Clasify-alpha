import ClasifyCore
import ClasifySkins
import SwiftUI
import UIKit

/// CLA-202 (E5): the iPhone body fills the phone: all black, with the screen and the flat wheel
/// at `PhoneLook`'s places, worked out from the phone's size and safe area.
struct PhoneDevice: View {
    let store: Store
    let artwork: Artwork
    /// CLA-249: the wheel's press taps.
    let feel: WheelFeel
    /// The skin's inputs, by way of the model (the center button's haptic tap).
    let send: (Action) -> Void

    var body: some View {
        PocketSkin(phoneState: store.state) { send($0) }
            .environment(\.artwork, artwork)
            .environment(\.wheelFeel, feel)
            .background(Color.black.ignoresSafeArea())
            .background(PhoneTouchProbe())  // CLA-239: log only
            .environment(\.moveFrames, Self.logMove)  // CLA-304: log only
            .environment(\.moveRuns) { MoveBoost.shared.set($0) }  // CLA-304: 120 Hz while a move runs
    }

    /// CLA-304: one play log line per screen move, with the screen's highest rate.
    @MainActor static func logMove(_ name: String, _ times: [Double]) {
        let screen = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
        PlayLog.shared.add(MoveFrames.line(name, times: times, screenMax: screen?.maximumFramesPerSecond ?? 0,
                                               lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled))
    }
}
