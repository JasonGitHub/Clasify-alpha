import ClasifyCore
import ClasifySkins
import SwiftUI

/// CLA-202, step 6: the iPhone app "myPod". Apple Music only, the 2D device only, portrait (#1184: on its side, the album screen).
/// It shows only the device: the iOS status bar is hidden (card CX).
@main
struct PhoneApp: App {
    @State private var model = PhoneModel()
    /// #1184: which ways the app may turn (`PhoneOrientation`).
    @UIApplicationDelegateAdaptor(PhoneOrientation.self) private var orientation
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            PhoneDevice(store: model.store, artwork: model.artwork.artwork, feel: model.wheelFeel,
                        send: { model.send($0) }, moveDriver: model.moveDriver)
                .environment(\.coverFlowGlide, model.frameRate.probe)  // CLA-308 (log only)
                .environment(\.innerDragLog) { PlayLog.shared.add($0) }  // #1248 (log only)
                .environment(\.nowCoverSquareLog) { [artwork = model.artwork] in PlayLog.shared.add(artwork.squareLine($0)) }  // #1232 (log only)
                .environment(\.frameRateRequests, model.frameRate.requests)  // CLA-364
                .background(PhoneWakeTouch(began: { model.touchBegan() }, ended: { model.touchesEnded() }))  // CLA-226
                .statusBarHidden(true)
                // #1184: the album screen may show or not: iOS asks which ways the app may turn again.
                .onChange(of: model.store.state.sidewaysAllowed, initial: true) { _, may in
                    model.turnTap.gate.allowed(may, at: Dependencies.live.now())  // CLA-462
                    PhoneOrientation.store = model.store
                    PhoneOrientation.update()
                    PhoneFoldCover.shared.watchScenes()  // #1293
                    PhoneDevice.reshape(store: model.store) { model.send($0) }  // #1267 way B
                }
                // CLA-461: hold on keeps the phone upright; hold off with the phone on its side turns it then.
                .onChange(of: model.store.state.hold) { _, _ in
                    PhoneOrientation.update()
                    PhoneDevice.reshape(store: model.store) { model.send($0) }
                }
                // #1265: setup ends or access goes off: the inner display's own looks hold it wide.
                .onChange(of: model.store.state.innerHoldsWide) { _, _ in
                    PhoneOrientation.update()
                    PhoneDevice.reshape(store: model.store) { model.send($0) }  // #1267 way B
                }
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
            #if SIM_WALK || (DEBUG && targetEnvironment(simulator))
            if new == .active, SimWalk.hand { SimHandLaunchLog.once(model.store) }  // #1267 (log only)
            #endif
            model.sceneActive(new == .active)  // CLA-226: Keep Screen On's dark state
        }
    }
}
