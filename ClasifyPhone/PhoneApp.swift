import ClasifyCore
import ClasifySkins
import SwiftUI

/// CLA-202, step 6: the iPhone app "myPod". Apple Music only, the 2D device only, portrait.
/// It shows only the device: the iOS status bar is hidden (card CX).
@main
struct PhoneApp: App {
    @State private var model = PhoneModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            PhoneDevice(store: model.store, artwork: model.artwork.artwork, feel: model.wheelFeel) { model.send($0) }
                .environment(\.coverFlowGlide, model.frameRate.probe)  // CLA-308 (log only)
                .environment(\.frameRateRequests, model.frameRate.requests)  // CLA-364
                .background(PhoneWakeTouch(began: { model.touchBegan() }, ended: { model.touchesEnded() }))  // CLA-226
                .statusBarHidden(true)
                .overlay { TextSharpProbe() }  // PROBE ONLY (branch claude/text-sharpness-probe): the simulator screenshots show it
        }
        // Back from the Settings app, Access is off checks again (as the Mac's didBecomeActive).
        .onChange(of: phase) { _, new in
            if new == .active {
                model.store.send(.activated)
                model.appActive()  // CLA-269
            }
        }
        // CLA-226: a battery play log line at each change of the app's state.
        .onChange(of: phase) { _, new in
            model.appPhase(new == .active ? "active" : new == .inactive ? "inactive" : "background")
        }
        // The haptic tick and the battery start when the first scene is active.
        .onChange(of: phase, initial: true) { _, new in
            if new == .active { model.startDevice() }
            model.sceneActive(new == .active)  // CLA-226: Keep Screen On's dark state
        }
    }
}
