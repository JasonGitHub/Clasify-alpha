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
            .environment(\.moveFrames, Self.logMove)  // CLA-304: log only
            .environment(\.firstRunFrames, Self.logFirstRun)  // first run "Fade in": log only
            .environment(\.firstRunCoverLog) { PlayLog.shared.add($0) }  // first run v2: covers loaded, log only
    }

    /// First run "Fade in" (CTO: frame cost measured): one play log line per part of the first
    /// run, with its frame steps, dropped frames and draw times.
    @MainActor static func logFirstRun(_ phase: String, _ times: [Double], _ draws: [Double]) {
        let screen = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
        PlayLog.shared.add(FirstRunFrames.line(phase, times: times, draws: draws, interval: 1.0 / 60,
                                               screenMax: screen?.maximumFramesPerSecond ?? 0,
                                               lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled))
    }

    /// CLA-304: one play log line per screen move, with the screen's highest rate.
    /// CLA-364: with what the move asked for and the display period seen during it.
    @MainActor static func logMove(_ name: String, _ times: [Double], _ request: FrameRateRequest.MoveReport?) {
        let screen = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
        PlayLog.shared.add(MoveFrames.line(name, times: times, screenMax: screen?.maximumFramesPerSecond ?? 0,
                                               lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled, request: request))
    }
}
