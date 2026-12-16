import ClasifyCore
import ClasifySkins
import SwiftUI

/// CLA-101: the skin with the K.3D.8 flip, in every build. The 2D device draws card BL's
/// look. In About, Play/Pause turns the device over to its steel back and back again. While
/// the 3D body shows, Space or a click on it turns it back. Leaving About shows the front.
///
/// Card BR, change 288: at the first launch ever, the device arrives in 3D before Hello. Then
/// it sends `.arrived`, which the reducer saves, as the 2D device fades in. With Reduce Motion, or with no Metal device,
/// it sends `.arrived` at once and shows nothing. Input waits in the reducer until then.
///
/// Card BR, changes 289 and 290: a color change on Pick Your Color, or on the Settings Color
/// row, spins the device once in 3D, in place of the color fade. With Reduce Motion it fades.
///
/// CLA-117, a trial: at each later launch of the app (not a window reopen), the device arrives
/// in 3D too, as the UserDefaults string `arrive.cold` says. Missing or "short" is change 303,
/// a 1.0 s turn that input hurries. "full" is change 288 with no Hello, and input waits until it
/// lands. "off" or any other value: no arrival. Reduce Motion or no Metal: no arrival.
///
/// Card BT row 2 (CLA-118): on About, the case is a handle (`K3DShowroom`). A drag turns the
/// device, a click turns it over, and on the back MENU (Esc or Delete) turns it to the front.
/// The first time About opens, the device nudges once. The UserDefaults string `about.turn`
/// says how: missing or "drag", a plain drag; "option", an Option-drag (a plain drag moves the
/// window); "off" or any other value, build 224's About.
///
/// CLA-105 D, change 308 (the showroom trial): on the back, a press held 1.2 s with no move
/// takes the device apart. Apart, a drag turns and tilts it, and a click puts it together and
/// turns it to the front. While it opens or closes, input waits.
///
/// CLA-130 (card BT row 4, changes 351-354): on any screen, Cmd + a two-finger swipe turns the
/// device (`K3DTurn`, `K3DTurnInput`), and Cmd + a pinch takes it apart or puts it together.
/// Cmd up turns it to the front. Until it is back on its front, input does nothing
/// (`Action.deviceTurned`).
struct K3DSpikeSkin: View {
    let store: Store
    let artwork: Artwork
    @State private var flip: K3DFlip

    /// CLA-117: the cold-start arrival, read once at launch.
    static let cold = K3DArrival.Cold(UserDefaults.standard.string(forKey: "arrive.cold"))
    /// This launch's arrival has started, or was skipped. A window opened later shows at once.
    @MainActor private static var launched = false
    /// CLA-118: the About showroom's mode, read once at launch.
    static let aboutTurn = K3DShowroom.Mode(UserDefaults.standard.string(forKey: "about.turn"))
    /// Change 297: the nudge showed once. Saved, so it never shows again.
    static let nudgedKey = "about.nudged"
    /// The drag on the case, from the press to the release.
    @State private var drag: K3DShowroom?
    /// The Option key is down: in the "option" mode, the case takes the drag only then.
    @State private var optionDown = false
    /// CLA-105 D: the press-and-hold on the back that takes the device apart.
    @State private var hold: Task<Void, Never>?
    /// The hold opened the device: the rest of this press does nothing.
    @State private var holdOpened = false
    /// CLA-119: the window's room round today's margins while the 3D body may show:
    /// `K3DRoom.extra`, with the top cut to the room the screen has (`WindowRoom.fit`).
    @State private var room = EdgeInsets()
    /// This skin's own window.
    @State private var window = WindowRoom.WindowRef()
    /// CLA-122: the room's split, for the window's `K3DRoomAnchor`.
    @Environment(\.roomSplit) private var split
    /// CLA-119: the last change that input sent and `colorChanged` already handled.
    @State private var handledCue: ColorCue?
    /// Card BR.1 (CLA-188): waits for the end of a spin during which the color changed.
    @State private var respin: Task<Void, Never>?
    /// Jason's recording 13:10 JST 12-04 (one frame in the new color as a color spin starts): the
    /// color the 2D device keeps while no spin sets it. Set before a pick reaches the screen and
    /// while a follow-up spin waits (`spinAgain`), cleared once the spin is set.
    @State private var heldColor: DeviceColor?
    /// CLA-196 (card DB.1 A): the body, color and screen the running Body spin ends in.
    @State private var spinTarget: ColorCue?
    /// CLA-130: the Cmd turn's pinch, and the landing that sends `.deviceTurned(false)`.
    @State private var cmdTurn = K3DTurn()
    @State private var landing: Task<Void, Never>?
    /// Build 308: applies the travel that waited at the turn's start, if no event comes after it.
    @State private var settling: Task<Void, Never>?
    /// CLA-97: the 3D views that this skin last reported open, for `watchViews`.
    @State private var viewsOpen: Set<View3D> = []
    /// CLA-97: the window is on screen and not fully covered (its occlusion state).
    @State private var visible = true
    /// CLA-163: the turn hint under the device, while it shows.
    @State private var turnHint: TurnHintWindow?

    /// Change 288: at the first launch, the very first frame already waits for the arrival, so
    /// the 2D device does not flash before the turn. The cold-start arrival waits the same way.
    init(store: Store, artwork: Artwork) {
        self.store = store
        self.artwork = artwork
        let arrives = !store.state.arrived || (!Self.launched && Self.cold != .off)
        _flip = State(initialValue: arrives ? .waiting : K3DFlip())
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        K3DFlipView(
            flip: flip, black: store.state.shownColor == .black, shape: shape, color: store.state.shownColor, held: heldColor,
            margin: DeviceWindow.margin + room, maxMargin: DeviceWindow.margin + K3DRoom.extra, onTap: showroom ? click : turn,
            onRoom: { needs in
                // CLA-196 (card DB.1 A): a Body spin set its room as it started (`keepRoom`). The
                // window's top then holds that room already, so `fit` must not run again.
                if needs && room != EdgeInsets() { return }
                // CLA-124 (Jason 15:19 JST 11-17: the device moved right at each open): no room
                // before the window is on screen. Else SwiftUI makes the window with the room at
                // the restored top-left, and the device lands 190 pt right of its place. The
                // arrivals fit in the margins alone (`K3DRoomTests.theArrivalsFitWithNoRoom`).
                // The first turn after an arrival starts with the window on screen, so it gets its room.
                let shown = window.window?.isVisible == true
                let new = needs && shown ? WindowRoom.fit(K3DRoom.extra, in: window.window) : EdgeInsets()
                split?.set(new)  // before `room`, so no layout pass sees the new room with the old split
                FrameTest.log("onRoom needs=\(needs) room=\(FrameTest.text(new))")
                room = new
                DeviceWindow.room = new  // CLA-162: `DeviceWindow.spot` finds the device inside the room
            }
        ) {
            PocketSkin(state: store.state) { action in input(action) }
            .environment(\.artwork, artwork)
            .background(K3DTurnInput(
                onSwipe: swiped, onPinch: pinched, onEnd: turnEnded, onPress: cmdPressed, onHold: cmdHeld, onClick: cmdClicked))
        }
        .overlay { if showroom { handle } }
        // CLA-119: the room goes round the device, and the window grows by the same amount on
        // each side in the same pass, so the device stays where it is on the screen.
        .padding(room)
        .background(WindowRoom(room: room, device: PocketSkin.size(store.state), window: window))
        .onModifierKeysChanged(mask: .option) { _, keys in optionDown = keys.contains(.option) }
        .task(id: store.state.top.screen) { await nudge() }
        .onChange(of: store.state.top.screen) { _, screen in
            K3DFlip.prepareBodies(store.state)  // CLA-196: both bodies ready before a Body change
            if screen != .about && !flip.arriving && !flip.isSpinning(at: .now) {
                flip = K3DFlip()
                drag = nil
                endHold()
                K3DFlip.releaseApart(shape)
                if store.state.deviceTurned { backOnFront() }
            }
        }
        .onChange(of: cue) { old, new in
            // Input's own changes were handled as they were sent. Other changes come here.
            if new == handledCue {
                handledCue = nil
                return
            }
            colorChanged(from: old, to: new)
        }
        .task { await arrive() }
        // CLA-196 (frame test on #575): also when the app opens on Settings or Pick Your myPod
        // (the screen-change hook above runs only on a change).
        .onAppear { K3DFlip.prepareBodies(store.state) }
        .onAppear { if FrameTest.on { FrameTest.input = { input($0) } } }  // CLA-196: the frame test's switches
        // CLA-97: the 3D views' seconds. Each start changes one of these values. A script's end
        // changes nothing (the flip is a clock), so the watch waits once until `flip.ends`.
        .task(id: ViewWatch(ends: flip.ends, turned: store.state.deviceTurned, screen: store.state.top.screen, visible: visible)) {
            await watchViews()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { note in
            guard let shown = note.object as? NSWindow, shown === window.window else { return }
            visible = shown.occlusionState.contains(.visible)
        }
        .onDisappear {
            report([])  // the window closed
            turnHint?.remove()
        }
        .onChange(of: turnHintShows, initial: true) { _, shows in showTurnHint(shows) }
    }

    /// The device's input: the keys, the wheel and the buttons. CLA-196: the window frame test
    /// sends its Body switches here too, as the Return key does.
    private func input(_ action: Action) {
        if store.state.deviceTurned { return }  // CLA-130: the screen faces away
        // CLA-117: the full arrival takes no input until it lands. The short one lands in
        // 0.25 s at most, and the input still does its job.
        if flip.holdsInput(at: .now) { return }
        flip.hurry(at: .now)
        // Change 301: while the device is not at rest on the front, MENU turns it to the
        // front and Play/Pause turns it over. Other input does nothing.
        if showroom, drag != nil || !flip.restsOnFront(at: .now) {
            if flip.isApart(at: .now) { return }  // CLA-105 D: apart, the keys do nothing
            if case .play = action, drag == nil {
                turn()
            } else if case .menu = action, drag == nil,
                      let front = K3DShowroom.front(flip: flip, reduceMotion: reduceMotion, at: .now) {
                flip = front
            }
            return
        }
        if case .play = action, store.state.top.screen == .about, !flip.arriving {
            turn()
        } else {
            // CLA-119 (build 269: the centre black, or white, as a color spin started): a
            // color step starts its spin in this same update. Started later, in
            // `.onChange`, the step showed one frame first, and PocketSkin's 0.45 s
            // color fade began; SwiftUI kept adding that fade over the spin's old color,
            // so the 2D colors overshot past it for the spin's first frames.
            // Jason's recording 13:10 JST 12-04: the spin's pictures are made after the state
            // changed and before the spin is set. A frame drawn then showed the new color flat
            // for one frame, so the 2D device keeps the color it shows until the spin is set. A
            // follow-up spin that waits (`respin`) holds its own color.
            // What puts a frame on screen in this one main-thread turn is not proven. Likely
            // cause: `ImageRenderer` (the pictures) runs a SwiftUI update and a Core Animation
            // commit, which also commits the window with the new state. The hold covers any frame
            // drawn between `store.send` and the end of this function, whatever commits it.
            let before = cue, holds = respin == nil
            if holds { heldColor = before.color }
            store.send(action)
            if cue != before {
                colorChanged(from: before, to: cue)
                handledCue = cue
            }
            if holds && respin == nil { heldColor = nil }
        }
    }

    /// CLA-163, card CE.1: the tour shows the turn hint (`Hint.tourTurn`, only with
    /// `hints.trial` on), and the device window shows. The tour gives the 3 s of rest, the
    /// hide on other input, the return, and the end at the first ⌘ turn (`.deviceTurned`).
    private var turnHintShows: Bool {
        store.state.hint == .tourTurn && visible && K3DFlip.canDraw
    }

    /// CLA-163, card CE.1: puts the ⌘ key and its words under the device, or fades them out.
    private func showTurnHint(_ shows: Bool) {
        guard shows else {
            turnHint?.end()
            turnHint = nil
            return
        }
        guard turnHint == nil, let window = window.window, window.isVisible else { return }
        let hint = TurnHintWindow(under: window, room: room)
        hint.onNudge = { nudgeForHint() }
        turnHint = hint
    }

    /// 393: on each press of the hint's ⌘ key, the device turns −16° and back in 1.6 s. Not
    /// with Reduce Motion, and only while it rests on the front with nobody moving it.
    private func nudgeForHint() {
        guard !reduceMotion, !showroom, drag == nil, !store.state.deviceTurned, flip.restsOnFront(at: .now) else { return }
        flip.show(screen: K3DSpike.snapshot(store.state, artwork: artwork), shape: shape)
        flip = flip.nudge(at: .now, time: K3DFlip.hintNudgeTime)
    }

    /// CLA-97: what `watchViews` runs again for.
    private struct ViewWatch: Equatable {
        let ends: Date, turned: Bool, screen: Screen, visible: Bool
    }

    /// CLA-97: reports each 3D view that opened or closed, so the day counts its seconds, now
    /// and once more when the running script ends. A covered window counts as all views closed.
    private func watchViews() async {
        reportViews()
        let wait = flip.ends.timeIntervalSinceNow
        guard wait > 0, wait < 60 else { return }  // `.waiting` ends in the far future: its start comes first
        try? await Task.sleep(for: .seconds(wait))
        if !Task.isCancelled { reportViews() }
    }

    private func reportViews() {
        let now = Date.now
        var open: Set<View3D> = []
        if visible {
            // The views never overlap, so no second counts twice: apart, in a Cmd turn or in
            // About, is apart only.
            let apart = flip.isApart(at: now)  // also true while the apart script runs
            if apart { open.insert(.apart) }
            if store.state.deviceTurned && !apart { open.insert(.turn) }
            // About flips with Play/Pause also when the showroom's drag is off, so not `showroom`.
            let about = store.state.top.screen == .about && !flip.arriving
            if about && !flip.restsOnFront(at: now) && !store.state.deviceTurned && !apart { open.insert(.aboutFlip) }
        }
        report(open)
    }

    private func report(_ open: Set<View3D>) {
        for view in View3D.allCases where open.contains(view) != viewsOpen.contains(view) {
            store.send(.view3D(view, open: open.contains(view)))
        }
        viewsOpen = open
    }

    /// The first launch ever has its arrival with Hello (change 288). A later launch has the
    /// cold-start trial (CLA-117), once per launch.
    private func arrive() async {
        let arrival = K3DArrival.pick(
            arrived: store.state.arrived, launched: Self.launched, cold: Self.cold, canTurn: !reduceMotion && K3DFlip.canDraw)
        Self.launched = true
        let state = store.state
        switch arrival {
        case .first:
            await arriveFirst(state)
        case .short:
            flip = K3DFlip.arriveShort { K3DSpike.snapshot(state, artwork: artwork) }
            // Input can hurry the turn (CLA-117): check its end often, so the device is at rest
            // as soon as it lands.
            while flip.arriving, flip.ends > .now {
                do { try await Task.sleep(for: .seconds(min(0.05, flip.ends.timeIntervalSinceNow))) } catch { break }
            }
            flip = K3DFlip()  // at rest on the front
        case .full:
            // CLA-117: change 288 on the screen the app opens on, with no Hello.
            flip = K3DFlip.arrive { K3DSpike.snapshot(state, artwork: artwork) }
            try? await Task.sleep(for: .seconds(K3DFlip.arriveTurn + K3DFlip.arriveFade))
            flip = K3DFlip()
        case .still:
            // Reduce Motion, no Metal, a window opened again, or "off": the 2D device shows at once.
            flip = K3DFlip()
            if !state.arrived { store.send(.arrived) }
        }
    }

    /// Change 288: the arrival, once ever. The 3D front shows the screen as it is at the start,
    /// Hello's first frame, with nothing written. Hello waits until `.arrived`, which goes 0.2 s
    /// (Hello's own wait) before the turn ends: so the first stroke lands as the turn ends and
    /// the 2D device starts to fade in. Nothing is written before that.
    private func arriveFirst(_ state: AppState) async {
        // Hello's clock is pinned to its start: a slow launch must not show a half-written word.
        let time = state.top.screen == .hello ? state.helloAt : nil
        flip = K3DFlip.arrive { K3DSpike.snapshot(state, artwork: artwork, time: time) }
        try? await Task.sleep(for: .seconds(K3DFlip.arriveTurn - K3DFlip.arriveHelloLead))
        store.send(.arrived)
        try? await Task.sleep(for: .seconds(K3DFlip.arriveHelloLead + K3DFlip.arriveFade))
        flip = K3DFlip()  // at rest on the front, as before
    }

    /// Changes 289 and 290: a new color on the same screen spins the device. During a spin the
    /// 3D screen stays live. Card BR.1 (CLA-188): a pick during a spin does not stop or turn it
    /// back; the spin ends in its own new color, and then, if the device's color differs, one
    /// more spin starts at once (`spinAgain`).
    private func colorChanged(from old: ColorCue, to new: ColorCue) {
        // CLA-196 (card DB.1 A): a Body change spins the device, or switches at once (`bodyChanged`).
        if old.body != new.body {
            bodyChanged(from: old, to: new)
            return
        }
        // During a spin or the short arrival (CLA-117), any new row, color or screen shows on the 3D front.
        if flip.takesInput(at: .now) {
            // CLA-119: with no key pressed: the press that made the change lets go a moment later.
            let wheel = WheelLook.released
            // CLA-196 (card DB.1 A): one more Body spin waits, and the device is the next body
            // already: the last part of this turn keeps its picture.
            if flip.nextSpinComes { return }
            // CLA-196 (card DB.1 A): in a Body spin the old body keeps its picture. A new color
            // before 90° is the color the new body comes in, with no second spin.
            if flip.isBodySpinning(at: .now) {
                if flip.beforeMiddle(at: .now) {
                    flip.bodyComes(shape, color: new.color, screen: K3DSpike.snapshot(store.state, artwork: artwork, wheel: wheel))
                    spinTarget = new
                    return
                }
                let spinColor = flip.spinColor(at: .now)
                flip.show(
                    screen: K3DSpike.snapshot(store.state, artwork: artwork, wheel: wheel, color: spinColor),
                    shape: shape.colored(spinColor ?? new.color))
                if let spinColor, spinColor != new.color { spinAgain(from: spinColor) }
                return
            }
            // Card BR.1: in the spin's new color, not a later pick's.
            let spinColor = flip.spinColor(at: .now)
            flip.show(
                screen: K3DSpike.snapshot(store.state, artwork: artwork, wheel: wheel, color: spinColor),
                shape: shape.colored(spinColor ?? new.color))
            // CLA-119: to 90° the 3D front shows the old color's picture.
            if let old = flip.oldColor(at: .now) {
                flip.show(old: K3DSpike.snapshot(store.state, artwork: artwork, wheel: wheel, color: old), shape: shape.colored(old))
            }
            if let spinColor, spinColor != new.color { spinAgain(from: spinColor) }
            return
        }
        // CLA-196 (CTO 12-03): every color change spins, the nano's colors too. A Body change does not.
        guard old.color != new.color, old.top.screen == new.top.screen else { return }
        startSpin(from: old.color)
    }

    /// The color spin's turn on this screen: Pick Your Color or the Settings Color row.
    private func startSpin(from old: DeviceColor, at start: Date? = nil) {
        let turn: Double
        switch store.state.top.screen {
        case .color: turn = K3DFlip.spinPick
        case .settings: turn = K3DFlip.spinSettings
        default: return
        }
        guard !reduceMotion, K3DFlip.canDraw, start != nil || flip.restsOnFront(at: .now) else { return }
        let state = store.state, wheel = WheelLook.released  // CLA-119: the centre button let go
        let new = state.shownColor
        flip = K3DFlip.spin(
            turn: turn, from: old, to: new, shape: shape, at: start,
            screen: { K3DSpike.snapshot(state, artwork: artwork, wheel: wheel, color: new) },
            old: { K3DSpike.snapshot(state, artwork: artwork, wheel: wheel, color: old) })
        // The frame test checks the colors on each side of 90° (the spin's middle).
        FrameTest.log("colorSpin from=\(old.rawValue) to=\(new.rawValue)"
            + " middle=\(FrameTest.media(flip.ends.addingTimeInterval(-flip.length / 2))) ends=\(FrameTest.media(flip.ends))")
    }

    /// Card BR.1 (CLA-188): a pick during a spin. One frame before the spin ends in `spinColor`,
    /// if the device's color is another one then, one more spin from `spinColor` starts at the
    /// end, so the 2D device never shows the later color first. Only the last pick counts: one
    /// wait per spin, at most one more spin.
    private func spinAgain(from spinColor: DeviceColor) {
        guard respin == nil else { return }
        let ends = flip.ends
        // Jason's recording 13:10 JST 12-04: from this spin's end until the next spin is set (its
        // pictures take some frames), the 2D device keeps this spin's color, not the later pick.
        heldColor = spinColor
        respin = Task { @MainActor in
            try? await Task.sleep(for: .seconds(max(0, ends.timeIntervalSinceNow - 1.0 / 60)))
            guard !Task.isCancelled else { return }  // CLA-196: a Body spin's wait may own `respin` now
            respin = nil
            defer { heldColor = nil }
            guard flip.ends == ends, cue.color != spinColor else { return }
            // Woken late (a busy main thread), the spin starts now, not part-way into its turn.
            startSpin(from: spinColor, at: max(ends, .now))
        }
    }

    /// CLA-196 (card DB.1 A, Jason 23:28 JST 12-03): a Body change on Pick Your myPod or in
    /// Settings spins the device: the old body turns to 90°, then the new one. Reduce Motion, no
    /// Metal, or another screen: the plain switch, at once. The window keeps the device's center.
    /// - In a Body spin before 90°, a new pick changes the body that comes in. After 90°, the
    ///   spin ends, then one more spin starts if the body changed (`bodySpinAgain`).
    /// - In a color spin (Settings, 0.5 s) before 90°, the Body spin takes over at the same point
    ///   of the turn. After 90° (at most 0.25 s left), the Body spin starts when it ends.
    private func bodyChanged(from old: ColorCue, to new: ColorCue) {
        let now = Date.now
        FrameTest.log("bodyChanged")  // CLA-196 (frame test run 10): when the change comes here
        let motion = Self.bodyTurn(new.top.screen) != nil && !reduceMotion && K3DFlip.canDraw && !flip.arriving
        if motion && flip.isBodySpinning(at: now) {
            if flip.beforeMiddle(at: now) {
                flip.bodyComes(shape, color: new.color, screen: K3DSpike.snapshot(store.state, artwork: artwork, wheel: WheelLook.released))
                spinTarget = new
            } else {
                bodySpinAgain()
            }
            keepRoom(from: old.size, to: new.size, spins: true)
            return
        }
        if motion, flip.heldBody != nil, flip.isSpinning(at: now) {
            // Codex on #561: a Body spin waits already; the held body and the target stay.
            bodySpinAgain()
            keepRoom(from: old.size, to: new.size, spins: true)
            return
        }
        respin?.cancel()
        respin = nil
        heldColor = nil  // a Body spin sets the colors now
        if motion, let spinColor = flip.spinColor(at: now) {
            let spun = ColorCue(top: old.top, color: spinColor, body: old.body, size: old.size)
            if let from = flip.oldColor(at: now) {
                let at = flip.ends.addingTimeInterval(-flip.length)
                startBodySpin(from: ColorCue(top: old.top, color: from, body: old.body, size: old.size), at: at)
                flip.pushed = keepRoom(from: old.size, to: new.size, spins: true)
                return
            } else {
                // Codex on #561: the old body turns to the end, as the 3D body draws the live one.
                flip.holdBody(K3DBody.shown(Self.state(store.state, showing: old)), color: spinColor)
                spinTarget = spun
                bodySpinAgain()
            }
            keepRoom(from: old.size, to: new.size, spins: true)
            return
        }
        if motion && flip.restsOnFront(at: now) {
            startBodySpin(from: old)
            // Jason's recording 23:15 JST 12-04: the device starts at its place and eases down.
            flip.pushed = keepRoom(from: old.size, to: new.size, spins: true)
            return
        }
        // The plain switch: any spin stops, and the new body shows at rest in its own color.
        spinTarget = nil
        if flip.isSpinning(at: now) { flip = K3DFlip() }
        keepRoom(from: old.size, to: new.size, spins: false)
    }

    /// CLA-196 (card DB.1 A): the Body spin's turn on this screen, or nil for none.
    private static func bodyTurn(_ screen: Screen) -> Double? {
        switch screen {
        case .pickBody: K3DFlip.spinPick
        case .settings: K3DFlip.spinSettings
        default: nil
        }
    }

    /// CLA-196 (card DB.1 A): a Body spin from `old` to the device now, from `start` or now.
    private func startBodySpin(from old: ColorCue, at start: Date? = nil) {
        guard let turn = Self.bodyTurn(store.state.top.screen) else { return }
        let state = store.state, wheel = WheelLook.released, before = Self.state(state, showing: old)
        flip = K3DFlip.bodySpin(
            turn: turn, from: K3DBody.shown(before), to: shape, fromColor: old.color, toColor: state.shownColor, at: start,
            screen: { K3DSpike.snapshot(state, artwork: artwork, wheel: wheel) },
            old: { K3DSpike.snapshot(before, artwork: artwork, wheel: wheel, color: old.color) })  // Codex on #561
        FrameTest.log("bodySpin oldPicture color=\(before.color.rawValue) shown=\(old.color.rawValue)")
        spinTarget = cue
    }

    /// CLA-196 (card DB.1 A): a pick after 90° of a spin. If the body is not the one the spin
    /// ends in, one more Body spin starts, timed so its turn starts as the running turn ends:
    /// no still moment at 0° between them (each spin rests at 0° for its fades).
    private func bodySpinAgain() {
        guard let turn = Self.bodyTurn(store.state.top.screen) else { return }
        // Codex on #561: this replaces a waiting color spin (`spinAgain`) or Body spin. The Body
        // spin ends in the latest color too, so nothing is lost.
        respin?.cancel()
        heldColor = nil  // the Body spin sets the colors
        // A spin is its fade, its turn, its fade. The next spin is made as this turn ends, with
        // its start one fade back, so it is at the start of its own turn then.
        let ends = flip.ends, fade = max(0, flip.length - turn) / 2
        let (turnEnds, next, due) = K3DFlip.nextSpin(after: ends, fade: fade, now: .now)
        flip.nextSpinComes = true  // the 2D device is the new body: it waits for the next spin
        // CLA-196 (frame test on #709 and #710): due now, the next spin starts in this update, so
        // no frame shows the new body at rest before it.
        if due {
            respin = nil
            return startNextSpin(ends: ends, at: next)
        }
        respin = Task { @MainActor in
            try? await Task.sleep(for: .seconds(max(0, turnEnds.timeIntervalSinceNow)))
            guard !Task.isCancelled else { return }  // a newer wait owns `respin` now
            respin = nil
            // Woken late (a busy main thread), the next spin still starts at its turn's start.
            startNextSpin(ends: ends, at: max(next, Date.now.addingTimeInterval(-fade)))
        }
    }

    /// CLA-196 (card DB.1 A): the spin after a running Body spin that ends at `ends`, from `start`:
    /// a Body spin, a color spin (the body came back in another color), or none.
    private func startNextSpin(ends: Date, at start: Date) {
        guard flip.ends == ends, let from = spinTarget else { return }
        if cue.body != from.body {
            startBodySpin(from: from, at: start)
        } else if cue.color != from.color {
            startSpin(from: from.color, at: start)  // the body came back in another color
        } else {
            flip.nextSpinComes = false  // the body came back: this spin ends as it is
        }
    }

    /// The state as it was when it showed `cue`: its screen and row, and in Settings its Body.
    private static func state(_ state: AppState, showing cue: ColorCue) -> AppState {
        var s = state
        s.top = cue.top
        if cue.top.screen != .pickBody { s.body = cue.body }
        // Jason's recording 23:15 JST 12-04: a Pink Nano to the Classic turns the setting Black
        // (`setBody`), and the old picture read "Color Black". It shows the old color again.
        if cue.top.screen != .color { s.color = cue.color }
        return s
    }

    /// CLA-196 (card DB.1 A, CTO 12-03): at a Body change the device's size changes in one
    /// step. `WindowRoom` moves the window's edges by half the change on each side, so the
    /// device's center stays. While the 3D body may show (`spins`), the room also grows by half
    /// the size the device lost on each side: the window keeps its size on that side, so the
    /// old body is never cut before 90°, and the room still holds `K3DRoom.extra` round the
    /// new body after it. At rest the room goes, and the window is the new body's only.
    /// It returns how far macOS pushes the window down (a taller body under the menu bar: the
    /// room above is less than half the growth), for the Body spin (`K3DFlip.pushed`).
    @discardableResult private func keepRoom(from old: CGSize, to new: CGSize, spins: Bool) -> Double {
        var r = room
        if spins && r == EdgeInsets() && window.window?.isVisible == true { r = WindowRoom.fit(K3DRoom.extra, in: window.window) }
        guard r != EdgeInsets(), old != new else { return 0 }
        let dx = (old.width - new.width) / 2, dy = (old.height - new.height) / 2
        let pushed = spins ? Double(max(0, -(r.top + dy))) : 0
        r = EdgeInsets(top: max(0, r.top + dy), leading: max(0, r.leading + dx), bottom: max(0, r.bottom + dy), trailing: max(0, r.trailing + dx))
        split?.set(r)  // before `room`, as in `onRoom`
        FrameTest.log("keepRoom spins=\(spins) device=\(FrameTest.text(old))->\(FrameTest.text(new)) room=\(FrameTest.text(room))->\(FrameTest.text(r)) pushed=\(pushed)")
        room = r
        DeviceWindow.room = r
        return pushed
    }

    /// The screen, its row and the device's color, for `colorChanged`.
    private var cue: ColorCue {
        ColorCue(top: store.state.top, color: store.state.shownColor, body: store.state.shownBody, size: PocketSkin.size(store.state))
    }

    /// CLA-196: the body drawn: the Body setting's, else the classic.
    private var shape: K3DBody { K3DBody.shown(store.state) }

    /// CLA-118: the About showroom is on.
    private var showroom: Bool {
        Self.aboutTurn != .off && store.state.top.screen == .about && !flip.arriving && K3DFlip.canDraw
    }

    /// Change 296: the handle over the device. On the front it is the case only, so the screen
    /// and the wheel keep their jobs. During a drag and on the back it is the whole device.
    private var handle: some View {
        let size = PocketSkin.size(store.state)
        let whole = drag != nil || flip.toBack || flip.isApart(at: .now)
        let shape = whole ? Path(CGRect(origin: .zero, size: size)) : K3DShowroom.casePath(shape)
        return Color.clear
            .frame(width: size.width, height: size.height)
            .contentShape(shape, eoFill: true)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { dragged($0.translation) }
                    .onEnded { _ in released() })
            .pointerStyle(drag == nil ? .grabIdle : .grabActive)
            .allowsHitTesting(Self.aboutTurn == .drag || optionDown || drag != nil)
    }

    /// Change 305 and 307: the device follows the drag once it passes 4 points. A turn that runs
    /// stops where it is at the press.
    private func dragged(_ translation: CGSize) {
        let now = Date.now
        if holdOpened || store.state.deviceTurned || (self.drag == nil && flip.apartRuns(at: now)) { return }
        if self.drag == nil, K3DFlip.canOpen(shape), K3DShowroom.canHold(flip: flip, at: now) { startHold() }  // CLA-196
        var drag = self.drag ?? K3DShowroom(flip: flip, at: now)
        if self.drag == nil, !flip.isResting(at: now) {
            flip = flip.held(angle: flip.angle(at: now), tilt: flip.tilt(at: now))
        }
        if drag.moved || abs(translation.width) + abs(translation.height) > K3DShowroom.slop {
            // The 3D front shows the screen as it is now: the picture is made before the turn.
            if flip.restsOnFront(at: now) { flip.show(screen: K3DSpike.snapshot(store.state, artwork: artwork), shape: shape) }
            flip = drag.changed(translation, flip: flip)
            if hold != nil, !drag.apart { endHold(release: true) }  // a move is not a hold
        }
        self.drag = drag
    }

    /// CLA-105 D: the hold starts. The prints and the parts' first frame are made now, so the
    /// device opens with no wait. After 1.2 s with no move, the device opens.
    private func startHold() {
        K3DFlip.prepareApart(shape)
        hold = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(K3DShowroom.holdTime)) } catch { return }
            hold = nil
            guard let drag, !drag.moved, showroom else { return }
            self.drag = nil
            holdOpened = true
            flip = flip.apart(at: .now)
        }
    }

    /// Stops a hold that has not opened the device. `release`: it frees the prints too.
    private func endHold(release: Bool = false) {
        guard let task = hold else { return }
        task.cancel()
        hold = nil
        if release, !flip.isApart(at: .now) { K3DFlip.releaseApart(shape) }
    }

    /// Changes 304 and 305: a click turns the device over; a drag goes on or comes back.
    private func released() {
        if holdOpened {
            holdOpened = false
            return
        }
        endHold(release: true)
        guard let drag else { return }
        self.drag = nil
        if !drag.moved, flip.restsOnFront(at: .now) { flip.show(screen: K3DSpike.snapshot(store.state, artwork: artwork), shape: shape) }
        flip = drag.ended(flip: flip, reduceMotion: reduceMotion, at: .now)
    }

    /// Change 304: a click on the 3D body where the handle is not (the screen or the wheel during
    /// a turn to the front) turns it over too.
    private func click() {
        guard drag == nil, !store.state.deviceTurned, !flip.apartRuns(at: .now) else { return }
        flip = K3DShowroom(flip: flip, at: .now).ended(flip: flip, reduceMotion: reduceMotion, at: .now)
    }

    /// Change 297: 1.4 s after About opens for the first time ever, the device turns −16° and back (386).
    /// Not with Reduce Motion, and only when the device rests on the front.
    private func nudge() async {
        let defaults = UserDefaults.standard
        guard showroom, !reduceMotion, !defaults.bool(forKey: Self.nudgedKey) else { return }
        do { try await Task.sleep(for: .seconds(K3DShowroom.nudgeDelay)) } catch { return }
        guard showroom, drag == nil, flip.restsOnFront(at: .now) else { return }
        defaults.set(true, forKey: Self.nudgedKey)
        flip.show(screen: K3DSpike.snapshot(store.state, artwork: artwork), shape: shape)
        flip = flip.nudge(at: .now)
    }

    /// Change 351: the swipe turns and tilts the device. A turn that runs stops where it is.
    private func swiped(_ dx: Double, _ dy: Double, way: InputWay?) {
        guard startTurn(way) else { return }
        flip = cmdTurn.swipe(dx: dx, dy: dy, flip: flip, at: .now)
        // Build 308: a single wheel line or a short drag sends no more events, so the travel
        // that waits for `K3DTurn.settle` is applied once it ends.
        guard cmdTurn.waitingX != 0 || cmdTurn.waitingY != 0, settling == nil else { return }
        settling = Task { @MainActor in
            try? await Task.sleep(for: .seconds(K3DTurn.settle + 0.01))
            settling = nil
            guard cmdTurn.waitingX != 0 || cmdTurn.waitingY != 0 else { return }
            flip = cmdTurn.swipe(dx: 0, dy: 0, flip: flip, at: .now)
        }
    }

    /// Change 354: the pinch takes the device apart or puts it together.
    private func pinched(_ amount: Double, began: Bool) {
        guard K3DFlip.canOpen(shape) else { return }  // CLA-196: the nano does not come apart
        if began, !flip.isApart(at: .now) { K3DFlip.prepareApart(shape) }
        guard startTurn(.turn3DTrackpad) else { return }
        flip = cmdTurn.pinched(amount, flip: flip, at: .now)
    }

    /// Change 355: a Cmd press with the mouse. The prints get ready, so a hold opens with no wait.
    private func cmdPressed() {
        if !flip.isApart(at: .now) { K3DFlip.prepareApart(shape) }
    }

    /// Change 355: a Cmd hold of 1.2 s with no move takes the device apart (the 308 motion).
    private func cmdHeld() {
        guard K3DFlip.canOpen(shape), !flip.isApart(at: .now), startTurn(.turn3DDrag) else { return }  // CLA-196
        flip = flip.apart(at: .now)
    }

    /// Change 355: a Cmd click puts the open device together where it is. Only Cmd up turns it
    /// to the front (353). A click on the closed device does nothing.
    private func cmdClicked() {
        guard flip.isApart(at: .now), !flip.apartRuns(at: .now) else {
            if !store.state.deviceTurned, !flip.isApart(at: .now) { K3DFlip.releaseApart(shape) }
            return
        }
        guard startTurn(.turn3DDrag) else { return }
        flip = flip.apart(at: .now, staysTurned: true)
    }

    /// The turn takes the device: the 3D front shows the screen as it is now, and input stops.
    /// CLA-97: a turn that starts counts once in `day_active`, by `way` (nil: not counted).
    private func startTurn(_ way: InputWay?) -> Bool {
        let now = Date.now
        guard K3DFlip.canDraw, drag == nil, K3DTurn.canTurn(flip, at: now) else { return false }
        landing?.cancel()
        landing = nil
        // Once per turn: a slow pinch sends many events before the device moves.
        guard !store.state.deviceTurned else { return true }
        if flip.restsOnFront(at: now) { flip.show(screen: K3DSpike.snapshot(store.state, artwork: artwork), shape: shape) }
        if let way { store.send(.inputUsed(way)) }
        store.send(.deviceTurned(true))
        return true
    }

    /// Change 353: Cmd up, or the app went to the back. The device goes to its front, once a
    /// take-apart that runs has ended, and input works again when it is there.
    private func turnEnded() {
        cmdTurn = K3DTurn()
        guard store.state.deviceTurned, landing == nil else { return }
        flip = K3DTurn.ended(flip: flip, reduceMotion: reduceMotion, at: .now)
        landing = Task { @MainActor in
            // A guard so input can never stay dead: a take-apart and the close take 4.5 s at most.
            let deadline = Date.now.addingTimeInterval(6)
            while !flip.restsOnFront(at: .now), Date.now < deadline {
                do { try await Task.sleep(for: .seconds(max(0.02, flip.ends.timeIntervalSinceNow))) } catch { return }
                // The take-apart that ran at Cmd up has ended: now the device closes.
                if flip.isResting(at: .now) { flip = K3DTurn.ended(flip: flip, reduceMotion: reduceMotion, at: .now) }
            }
            if !flip.restsOnFront(at: .now) { flip = K3DFlip() }
            backOnFront()
        }
    }

    /// The device is on its front again: all input works.
    private func backOnFront() {
        landing?.cancel()
        landing = nil
        cmdTurn = K3DTurn()
        if store.state.top.screen != .about { K3DFlip.releaseApart(shape) }
        store.send(.deviceTurned(false))
    }

    private func turn() {
        guard !flip.arriving, !flip.isSpinning(at: .now), !store.state.deviceTurned else { return }  // no flip during an arrival or a spin
        // The 3D front shows the screen as it is now. The snapshot is made before the turn starts.
        flip.turn { K3DSpike.snapshot(store.state, artwork: artwork) }
    }
}

/// What a color spin starts from: the screen, its rows, and the device's color (changes 289
/// and 290). During a spin, any change of it takes a new picture for the 3D front.
private struct ColorCue: Equatable {
    let top: Frame
    /// CLA-196: the color, not only Black or not, and the body.
    let color: DeviceColor
    let body: DeviceBody
    /// CLA-196 (card DB.1 A): the device's size, for the window's room at a Body change.
    let size: CGSize
}
