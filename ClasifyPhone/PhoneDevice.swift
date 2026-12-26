import ClasifyCore
import ClasifySkins
import QuartzCore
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
    /// Move-120 plan 3: the phone's move clock (`PhoneModel.moveDriver`).
    var moveDriver: MoveDriver? = nil
    /// The iPhone's Light or Dark Mode, for the look (`DarkMode.auto`).
    @Environment(\.colorScheme) private var colorScheme

    /// What the look depends on. Core takes the iPhone's mode only in front, so it goes again when
    /// the app comes back.
    private struct Look: Equatable { var dark: Bool, front: Bool, setting: DarkMode }

    var body: some View {
        // iPhone Duo outer display: the whole window's size, safe area included, gives its shape at
        // the start and after each change (a fold moves the app to the other display).
        // #1267 way B: the skin is drawn turned on the Duo's inner display held upright.
        InnerTurnWindow(turn: InnerTurnState.shared.turn, size: InnerTurnState.shared.size,
                        read: { size in Self.shape(size, store: store, send: send) }) {
            PocketSkin(phoneState: store.state) { send($0) }
                .environment(\.artwork, artwork)
                .environment(\.wheelFeel, feel)
                .background(Color.black.ignoresSafeArea())
        }
            // The screens read the mode themselves in the same frame (`PhonePalette`); this one is for
            // the lock screen card and the log.
            .onChange(of: Look(dark: colorScheme == .dark, front: store.state.appFront, setting: store.state.darkMode), initial: true) { _, look in
                guard look.front else { return }
                store.send(.systemLook(dark: look.dark))
                Self.logLook(store.state.lookLine)
            }
            .overlay { PhoneFoldCoverView() }  // #1293: black while a closed Duo's window is still wide
            .environment(\.moveDriver, moveDriver)  // move-120 plan 3: nil = today's moves
            .environment(\.moveFrames, Self.logMove)  // CLA-304: log only
            .environment(\.moveMarker) { AnyView(MoveMarker()) }  // move-120: log only
            .environment(\.moveTrace, MoveTrace.shared.sink)  // CLA-375: log only
            .environment(\.paneEdgeMarker) { AnyView(PaneEdgeMarker()) }  // CLA-375: log only
            .environment(\.firstRunFrames, Self.logFirstRun)  // first run "Fade in": log only
            .environment(\.firstRunCoverLog) { PlayLog.shared.add($0) }  // first run v2: covers loaded, log only
            .environment(\.firstRunMark) { Self.marks[$0] = CACurrentMediaTime() }  // first run 120: log only
    }

    /// One play log line for the look when it changes (log only).
    @MainActor static func logLook(_ line: String) {
        guard line != lastLook else { return }
        lastLook = line
        PlayLog.shared.add(line)
    }
    @MainActor private static var lastLook = ""

    /// iPhone Duo outer display (Jason's BUILD OK 01:00 JST 12-23): sends the window's shape
    /// (`PhoneScreen.sent`) when it differs from the store's, with one play log line.
    @MainActor static func shape(_ read: CGSize, store: Store, send: @escaping (Action) -> Void, again: Bool = false) {
        sink = (store, send)
        // #1267 way B (Builder 5's Duo run 51587941163): the size is the scene's window, never the
        // layout read, which the turned frame can change (`WindowSize`, tested in Core).
        let windowScene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let bounds = windowScene?.coordinateSpace.bounds.size
        let picked = WindowSize.pick(scene: bounds.map { (width: Double($0.width), height: Double($0.height)) },
                                     layout: (width: Double(read.width), height: Double(read.height)))
        let size = CGSize(width: picked.width, height: picked.height)
        // #1267 way B: the same size twice is one change (Simulator 18:27 JST 12-24: ~50 lines in
        // 36 ms); a new turning rule sends the same size `again`.
        guard again || size != lastSize else { return }
        lastSize = size  // before the work below, which can bring a scene change back here
        let seen = PhoneScreen.shape(width: Double(size.width), height: Double(size.height))
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let side = PhoneOrientation.displayShortSide(scene)
        // #1293: a close leaves the window wide on the outer display: the front screen stays black
        // until it is tall, and the turn to upright goes with no animation.
        // In front: active or about to be (a close may pass through inactive); not in the background.
        let inFront = scene.map { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive } ?? false
        let covered = PhoneFoldCover.shared.update(size: size, displayShortSide: side, inFront: inFront)
        // #1184: a fold moves the window to the other display: iOS asks again which ways it may turn.
        PhoneOrientation.update(instant: covered)
        // The outer display's wide window (on the way to the background) is sent as short.
        // #1267 way B: a tall window on the inner display that turns wide only is sent as wide,
        // and the album screen is drawn turned (`InnerTurnState`).
        let turns = PhoneOrientation.turning(scene)
        InnerTurnState.shared.update(size: size, scene: scene, turns: turns, displayShortSide: side)
        let shape = PhoneScreen.sent(seen, displayShortSide: side, turns: turns)
        // #1267 (CTO): each new window size, with its display, so a Simulator run shows the
        // moment at an unfold before iOS turns the window (log only, sizes only).
        PlayLog.shared.add("window: \(Int(size.width.rounded())) x \(Int(size.height.rounded())) pt, display \(Int(side.rounded())) pt, "
                           + "mask \(PhoneOrientation.mask(scene).rawValue), shape \(seen)" + (shape == seen ? "" : ", sent \(shape)"))
        // #1184 (CTO): a window wider than high on the Duo's outer display, which never turns, for
        // Jason's hand test (log only, sizes only).
        if size.width > size.height && side >= PhoneScreen.phoneMaxSide && side < PhoneScreen.innerMinSide {
            PlayLog.shared.add("sideways: wide frame on the outer display (\(Int(size.width.rounded())) x \(Int(size.height.rounded())) pt)")
        }
        guard shape != store.state.phoneScreen else { return }
        PlayLog.shared.add("screen shape: \(shape) sent" + (seen == shape ? "" : ", \(seen) seen")
                           + " (\(Int(size.width.rounded())) x \(Int(size.height.rounded())) pt)")
        send(.screenShape(shape))
    }

    /// #1267 way B: the window's last size, so a new turning rule is checked again with no new size.
    @MainActor static var lastSize: CGSize = .zero
    /// #1267 way B: the store and its send, for a scene change with no new layout (`sceneChanged`).
    @MainActor static var sink: (store: Store, send: (Action) -> Void)?

    /// #1267 way B: the scene's geometry changed (`PhoneFoldCover`): the window's size is read
    /// again from the scene, so the shape and the turn never wait for a layout read.
    @MainActor static func sceneChanged() {
        guard let sink else { return }
        shape(lastSize, store: sink.store, send: sink.send)
    }

    /// #1267 way B: the turning rule changed (the album screen may show, or not): the same window
    /// is sent again, as it may now be drawn turned, or no longer.
    @MainActor static func reshape(store: Store, send: @escaping (Action) -> Void) {
        guard lastSize != .zero else { return }
        shape(lastSize, store: store, send: send, again: true)
    }

    /// First run "Fade in" (CTO: frame cost measured): one play log line per part of the first
    /// run, with its frame steps, dropped frames and draw times.
    /// First run 120: with what the phase asked, the display period, the link's ticks, and for
    /// the exit when the main menu was first built.
    @MainActor static func logFirstRun(_ phase: String, _ times: [Double], _ draws: [Double]) {
        let screen = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
        let link = times.first.flatMap { first in
            PhoneFrameRate.current?.requests.phase(from: first, to: times.last ?? first)
        }
        var marks: [(String, Double)] = []
        if phase == "exit", let built = Self.marks["menu built"] { marks.append(("menu built", built)) }
        // First-run freezes (log only): the work inside each of the two longest steps.
        let notes = FirstRunFrames.longestSteps(times, count: 2).map { MainWork.shared.note(from: times[$0], to: times[$0 + 1]) }
        PlayLog.shared.add(FirstRunFrames.line(phase, times: times, draws: draws, interval: 1.0 / 60,
                                               screenMax: screen?.maximumFramesPerSecond ?? 0,
                                               lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled,
                                               link: link, marks: marks, notes: link == nil ? [] : notes))
    }

    /// First run 120 (log only): the times of the first run's marks, on the frames' clock.
    @MainActor static var marks: [String: Double] = [:]

    /// CLA-304: one play log line per screen move, with the screen's highest rate.
    /// CLA-364: with what the move asked for and the display period seen during it.
    @MainActor static func logMove(_ name: String, _ times: [Double], _ request: FrameRateRequest.MoveReport?) {
        let screen = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }.first
        // Move-120 (Codex on #1037, #1059): the markers ride with the sliding screens and, in the
        // doors, with the pane's door and the title bar; flips and flights move parts they are not in, so their drawn
        // steps are not measured (no field, SwiftUI's frames).
        var request = request
        if !Self.measured.contains(name) {
            request?.drawn = nil
            request?.drawnTimes = nil
        }
        let device = MoveFrames.Device(thermal: Self.thermal(ProcessInfo.processInfo.thermalState),
                                       reduceMotion: UIAccessibility.isReduceMotionEnabled)
        // Smooth moves PR 1 (log only): the work in the move's two longest steps (`MainWork`).
        let work = MainWork.shared
        PlayLog.shared.add(MoveFrames.line(name, times: times, screenMax: screen?.maximumFramesPerSecond ?? 0,
                                               lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled, device: device,
                                               request: request,
                                               note: work.on ? { work.note(from: $0, to: $1, top: 3) } : nil))
    }

    /// Move-120: the moves whose drawn steps the markers measure.
    nonisolated static let measured: Set<String> = ["push", "pop", "doors open", "doors close"]

    /// Move-120 probe: the phone's heat in the move line's words.
    nonisolated static func thermal(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: "nominal"
        case .fair: "fair"
        case .serious: "serious"
        case .critical: "critical"
        @unknown default: "unknown"
        }
    }
}
