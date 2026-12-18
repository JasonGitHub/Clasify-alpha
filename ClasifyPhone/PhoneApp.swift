import ClasifyCore
import ClasifySkins
import SwiftUI
import AVFAudio
import MediaPlayer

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
                // The hidden Click lab switch (`clicklab.on`, 7 Center presses on About). Remove before 1.0.
                .overlay(alignment: .topTrailing) { ClickLabGate(store: model.store) }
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
        // Switched off: the clicks go back to the original levels.
        .onChange(of: store.state.clickLab) { _, on in
            if !on { Clicker.shared.calibrate(ClickCalibration()) }
        }
    }
}

private struct ClickLab: View {
    @State private var visible = false
    @State private var settings = ClickCalibration()
    @State private var message = ""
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
                        Picker("Mode", selection: $settings.mode) {
                            ForEach(ClickCalibration.Mode.allCases, id: \.self) { mode in
                                Text(mode.rawValue.capitalized).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        Section("System volume • affects music too") {
                            LabVolumeSlider().frame(height: 34)
                            TimelineView(.periodic(from: .now, by: 0.2)) { _ in
                                let volume = Double(session.outputVolume)
                                let gain = settings.gain(volume: volume, speaker: speaker)
                                Text("Volume \(volume, format: .percent) · Click gain \(Double(gain), format: .percent)")
                                    .monospacedDigit()
                                if !speaker { Text("Speaker disconnected. Using original levels.") }
                            }
                            if settings.mode == .reference {
                                Text("Choose the sound you like at 20–40% volume. Save it as the target for Compensated.")
                                Button("Use current speaker volume as target") {
                                    let volume = Double(session.outputVolume)
                                    guard speaker, (0.20...0.40).contains(volume) else {
                                        message = "Select the iPhone speaker and set volume to 20–40%."
                                        return
                                    }
                                    message = ""
                                    settings.target = volume
                                }
                            }
                            if !message.isEmpty { Text(message) }
                            Text("Target \(settings.target, format: .percent)")
                            Button(burst == nil ? "Play 20 clicks" : "Stop") {
                                if burst == nil { play() } else { stop() }
                            }
                        }
                        Section("Speaker measurements") {
                            Text("In Original, measure each burst externally at 5%, 10%, … 100%. Paste 20 increasing median dB levels, separated by spaces.")
                            TextField("Optional dB levels", text: $settings.readings, axis: .vertical)
                            Text(settings.measured ? "Measured curve ready." : settings.readings.isEmpty
                                 ? "Compensated uses an uncalibrated estimate."
                                 : "Invalid curve. Using original levels.")
                        }
                    }
                    .navigationTitle("Click calibration")
                    .toolbar { Button("Done") { visible = false } }
                }
            }
            .onChange(of: settings) { _, value in
                stop()
                Clicker.shared.calibrate(value)
            }
            .onChange(of: phase) { _, value in
                if value != .active { stop() }
            }
    }

    private func play() {
        guard speaker, session.outputVolume > 0 else {
            message = "Use the iPhone speaker with volume above zero."
            return
        }
        message = ""
        burst = Task { @MainActor in
            defer { if !Task.isCancelled { burst = nil } }
            for _ in 0..<20 {
                guard !Task.isCancelled, speaker, phase == .active else { return }
                Clicker.shared.click()
                do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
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
