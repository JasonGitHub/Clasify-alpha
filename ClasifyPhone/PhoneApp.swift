import ClasifyCore
import ClasifySkins
import SwiftUI
import AVFAudio
import MediaPlayer

/// CLA-202, step 6: the iPhone app "myPod". Apple Music only, the 2D device only, portrait (#1184: on its side, the album screen).
/// It shows only the device: the iOS status bar is hidden (card CX).
@main
struct PhoneApp: App {
    @State private var model = PhoneModel()
    /// #1184: which ways the app may turn (`PhoneOrientation`).
    @UIApplicationDelegateAdaptor(PhoneOrientation.self) private var orientation
    @Environment(\.scenePhase) private var phase
    /// CLA-375 proof (log only): the hidden Click lab row "Screen moves off the clock". Remove before 1.0.
    @AppStorage(PhoneModel.movesOffKey) private var movesOff = false

    var body: some Scene {
        WindowGroup {
            PhoneDevice(store: model.store, artwork: model.artwork.artwork, feel: model.wheelFeel,
                        send: { model.send($0) }, moveDriver: PhoneModel.labs.movesOff(stored: movesOff) ? nil : model.moveDriver)
                .environment(\.coverFlowGlide, model.frameRate.probe)  // CLA-308 (log only)
                .environment(\.nowCoverSquareLog) { [artwork = model.artwork] in PlayLog.shared.add(artwork.squareLine($0)) }  // #1232 (log only)
                .environment(\.frameRateRequests, model.frameRate.requests)  // CLA-364
                .background(PhoneWakeTouch(began: { model.touchBegan() }, ended: { model.touchesEnded() }))  // CLA-226
                .statusBarHidden(true)
                // #1184: the album screen may show or not: iOS asks which ways the app may turn again.
                .onChange(of: model.store.state.sidewaysAllowed, initial: true) { _, _ in
                    PhoneOrientation.store = model.store
                    PhoneOrientation.update()
                }
                // The hidden Click lab switch (`clicklab.on`, 7 Center presses on About). Remove before 1.0.
                // The store build (`PHONE_STORE`) has no lab: no button, no sheet, no click player choice.
                #if !PHONE_STORE
                .overlay(alignment: .topTrailing) { ClickLabGate(store: model.store) }
                #endif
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
            if new == .active {
                model.startDevice()
                PhoneModel.logClickLabSwitches()  // log only: the Click lab switches (remove before 1.0)
            }
            model.sceneActive(new == .active)  // CLA-226: Keep Screen On's dark state
        }
    }
}

#if !PHONE_STORE
/// The Click lab button, only while the hidden switch is on. Its own small view, so a change of
/// the store redraws only this, and with the switch off the lab is never built.
private struct ClickLabGate: View {
    let store: Store

    var body: some View {
        #if DEBUG
        let argument = ProcessInfo.processInfo.arguments.contains("-ClickCalibration")  // Xcode runs
        #else
        let argument = false
        #endif
        Group {
            if store.state.clickLab || argument { ClickLab() }
        }
        .onChange(of: store.state.clickLab || argument) { _, active in
            if !active { Clicker.shared.useSystemSound(false) }
        }
    }
}

private struct ClickLab: View {
    @State private var visible = false
    @State private var systemSound = false
    @State private var switching = false
    @State private var rapid = false
    @State private var message = ""
    /// Root fix proof (CTO 12-19): keeps the Cover Flow strip on the clock at 60 Hz. Remove before 1.0.
    @AppStorage(PhoneFrameRate.clock60Key) private var clock60 = false
    /// CLA-375 proof: push, pop and doors as SwiftUI animates them (no move clock). Remove before 1.0.
    @AppStorage(PhoneModel.movesOffKey) private var movesOff = false
    @State private var burst: Task<Void, Never>?
    @Environment(\.scenePhase) private var phase

    private var session: AVAudioSession { .sharedInstance() }

    private var speaker: Bool {
        let outputs = session.currentRoute.outputs
        return outputs.count == 1 && outputs.first?.portType == .builtInSpeaker
    }

    var body: some View {
        Button("Click lab") { visible = true }
            .buttonStyle(.borderedProminent)
            .sheet(isPresented: $visible, onDismiss: stop) {
                NavigationStack {
                    Form {
                        Section("Playback") {
                            Picker("Player", selection: Binding(get: { systemSound }, set: selectPlayer)) {
                                Text("A · Media").tag(false)
                                Text("B · System").tag(true)
                            }
                            .pickerStyle(.segmented)
                            .disabled(switching)
                            Text("Both use the same Classic click. System may sound through the phone speaker even with headphones connected.")
                            if !message.isEmpty { Text(message) }
                        }
                        Section("Media volume • affects music too") {
                            LabVolumeSlider().frame(height: 34)
                            TimelineView(.periodic(from: .now, by: 0.2)) { _ in
                                let volume = Double(session.outputVolume)
                                Text("Media \(volume, format: .percent)")
                                    .monospacedDigit()
                                if !speaker { Text("External audio route active.") }
                            }
                            Toggle("Rapid clicks (25 ms apart)", isOn: $rapid)
                                .disabled(burst != nil)
                            Button(burst == nil ? "Play 20 clicks" : "Stop") {
                                if burst == nil { play() } else { stop() }
                            }
                            .disabled(switching)
                        }
                        Section("Cover Flow") {
                            Toggle("Strip on clock at 60 Hz", isOn: $clock60)
                                .onChange(of: clock60) {
                                    PhoneFrameRate.current?.stripWay()
                                    PhoneModel.logClickLabSwitches()
                                }
                        }
                        Section("Screen moves") {
                            Toggle("Screen moves off the clock", isOn: $movesOff)
                                .onChange(of: movesOff) { PhoneModel.logClickLabSwitches() }
                        }
                        Section("Listen on the phone") {
                            Text("Compare A and B at 25%, zero and full media volume. Repeat with Silent Mode on. Tap Done to try the selected player on the wheel.")
                        }
                    }
                    .navigationTitle("Click lab")
                    .toolbar { Button("Done") { visible = false } }
                }
            }
            .onDisappear(perform: stop)
            .onChange(of: phase) { _, value in
                if value != .active { stop() }
            }
    }

    private func selectPlayer(_ enabled: Bool) {
        stop()
        switching = true
        Clicker.shared.useSystemSound(enabled) { success in
            systemSound = success && enabled
            message = success ? "" : "Could not register the system sound. Media is active."
            switching = false
        }
    }

    private func play() {
        let interval = Duration.milliseconds(rapid ? 25 : 150)
        burst = Task { @MainActor in
            defer { if !Task.isCancelled { burst = nil } }
            for _ in 0..<20 {
                guard !Task.isCancelled, phase == .active else { return }
                Clicker.shared.click()
                do { try await Task.sleep(for: interval) } catch { return }
            }
        }
    }

    private func stop() {
        burst?.cancel()
        burst = nil
    }
}

private struct LabVolumeSlider: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView { MPVolumeView() }
    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}
#endif
