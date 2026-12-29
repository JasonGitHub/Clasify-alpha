import ClasifyCore
import QuartzCore
import SwiftUI

/// The click wheel. A turn sends `.wheel` detents. MENU, prev, next, play and the center
/// button send their actions. It only maps input to actions.
struct ClickWheel: View {
    let input: @MainActor (Action) -> Void
    /// CLA-370: the screen follows the thumb (`AppState.wheelFollows`): on the phone a turn sends
    /// `.wheelFollow` with its angle in place of `.wheel` detents (not with Reduce Motion on).
    var follows = false
    /// #1491: the big letter shows and stays while the thumb turns (`AppState.lettersFollowThumb`):
    /// the touch, each 4 degrees of the turn and the lift send `.wheelThumb`.
    var letters = false
    /// Silver: a white wheel with gray labels. Black: a dark gray wheel with near white labels.
    var color = DeviceColor.silver
    /// False in snapshot tests, which cannot draw the AppKit scroll view.
    var catchesScroll = true
    /// When the center starts to glow: on Hello (card AT, change 166) and after the first turn
    /// on the color pick (card AW, change 150). Nil: no glow.
    var glowFrom: Double?
    /// When the fingertip dot's loop starts, on the color pick until the first turn (card BQ,
    /// change 287).
    var fingerFrom: Double?
    /// The labels that glow for a first-time hint (card BA, change 151), and when they started.
    /// The tour's step 2 lights Previous and Next together (card BA.1, change 199).
    var label: LabelGlow?
    /// First run v2 (spec section 3): the iPhone's Hello takes the cool white light and wrap.
    /// Every other center glow keeps the built look.
    var centerLight: Bool
    /// CLA-196: the wheel's size and its center button's radius, in points. The classic's are
    /// the mockup's. The nano has its own: `K3DTry.wheel`.
    var wheelSize = ClickWheel.size, buttonRadius = ClickWheel.centerRadius
    /// CLA-196: the nano's label centers in the wheel (`K3DTry.nanoLabels`), where its 3D model has
    /// them. Empty: the classic's places.
    var labelSpots: [Zone: CGPoint] = [:]
    /// CLA-196: the nano's colors tint the center button, as its 3D body's tint does. Nil: none.
    var buttonTint: Color?
    /// CLA-202: the iPhone's flat wheel: a ring and a center, each a soft top-to-bottom shade
    /// with thin edge lines, and one label color. Nil: card BL's look.
    var flat: Flat?
    /// CLA-248: which part of the ring each key presses. The iPhone passes `.quarters`; the Mac
    /// keeps the mockup's label rectangles.
    var pressAreas = PressAreas.labels

    /// CLA-248 (Jason 13:57 JST 12-13, iPhone only): the label rectangles of the mockup, or the
    /// whole ring in 4 quarters around the labels. A value the phone sets, so the press math has
    /// one switch and no device check, and a test reaches both.
    enum PressAreas: Equatable, Sendable { case labels, quarters }

    /// CLA-229: how the iPhone's wheel leans: toward a unit direction (y down), by `degrees`,
    /// at `scale`, with the press spot and the turn dip at their strengths. View state only.
    /// CLA-249: `reach` is k, the finger's distance from the middle over the wheel's radius.
    struct Lean: Equatable {
        var dx: CGFloat = 0, dy: CGFloat = 0
        var degrees = 0.0
        var scale: CGFloat = 1
        var press = 0.0, turn = 0.0
        var reach: CGFloat = 0
        /// The turn shade's centre distance from the middle, as a share of the wheel's width
        /// (`TurnBand`).
        var band: CGFloat = Flat.spotOut

        /// CLA-249: the ring pressed at `point` on a wheel of `size` points: the wheel tips
        /// toward the finger, more the nearer the rim. A center press does not tip (`ClickWheel`
        /// does not call this for the center).
        static func press(at point: CGPoint, size: CGFloat) -> Lean {
            let (dx, dy, k) = toward(point, size: size)
            return Lean(dx: dx, dy: dy, degrees: Flat.pressTilt * Double(k), scale: Flat.pressScale, press: 1, reach: k)
        }

        /// A turn with the finger at `point` on a wheel of `size` points: the wheel tips toward it.
        /// `band`: the shade's distance (`TurnBand.next`); nil: the finger's band distance.
        static func turn(at point: CGPoint, size: CGFloat, band: CGFloat? = nil) -> Lean {
            let (dx, dy, k) = toward(point, size: size)
            return Lean(dx: dx, dy: dy, degrees: Flat.turnTilt * Double(k), turn: 1, reach: k,
                        band: band ?? TurnBand.target(reach: k))
        }

        /// The unit direction from the wheel's middle to `point`, and k, at most 1.
        static func toward(_ point: CGPoint, size: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
            let x = point.x - size / 2, y = point.y - size / 2, d = hypot(x, y)
            guard d > 0.001, size > 0 else { return (0, 0, 0) }
            return (x / d, y / d, min(d / (size / 2), 1))
        }

        /// The press spot's center, as a share of the wheel's box: on the finger.
        var pressSpot: UnitPoint {
            UnitPoint(x: 0.5 + Flat.pressOut * reach * dx, y: 0.5 + Flat.pressOut * reach * dy)
        }

        /// The turn dip's center: `band` out toward the finger.
        var turnSpot: UnitPoint { UnitPoint(x: 0.5 + band * dx, y: 0.5 + band * dy) }

        /// Back at rest, toward the same side and at the same distance, so the release does not swing.
        var rest: Lean { Lean(dx: dx, dy: dy, band: band) }
    }

    /// The turn shade in a band (Jason's build OK 14:34 JST 12-18, Designer 2's spec
    /// wheel-band-build-spec.md): its centre sits `clamp(0.5 x reach, 0.30, 0.42)` of the wheel's
    /// width from the middle, toward the finger, and moves to a new distance eased with a ~70 ms
    /// time constant, so the thumb's wobble does not shake it. Around the wheel it follows the
    /// finger at once (no animation, `turnAnimation`).
    enum TurnBand {
        static let inner: CGFloat = 0.30, outer: CGFloat = Flat.spotOut, tau = 0.07

        static func target(reach: CGFloat) -> CGFloat { min(max(0.5 * reach, inner), outer) }

        /// The distance after `dt` seconds from `band` toward the finger's (`reach`). nil `band`:
        /// the turn starts, the shade starts at the finger's distance.
        static func next(_ band: CGFloat?, reach: CGFloat, dt: Double) -> CGFloat {
            let to = target(reach: reach)
            guard let band else { return to }
            return to + (band - to) * CGFloat(exp(-max(0, dt) / tau))
        }
    }

    /// The animation of a lean change from a drag event: the press becoming a turn fades in
    /// (`Flat.down`); while the turn goes on, none, so the shade and the tilt follow the finger
    /// in the same frame.
    static func turnAnimation(turning: Bool) -> Animation? { turning ? nil : Flat.down }

    struct LabelGlow {
        var zones: [Zone]
        var from: Double
        /// First run v2 (spec section 3): the tour's Play, Next and MENU hints breathe on the
        /// iPhone. Every other hint keeps the built glow.
        var breathes = false

        /// The glow's strength `t` seconds after the hint shows (CLA-86): 0 at the start, 1 at
        /// 1.2 s and 0 again at 2.4 s, then again. Each half is eased as CSS ease-in-out,
        /// cubic-bezier(.42, 0, .58, 1).
        nonisolated static func strength(at t: Double) -> Double {
            let half = Hello.pulse / 2
            let phase = max(t, 0).truncatingRemainder(dividingBy: Hello.pulse)
            return easeInOut(phase < half ? phase / half : 2 - phase / half)
        }

        /// cubic-bezier(.42, 0, .58, 1) at `x`: finds the curve point with that x by bisection,
        /// and returns its y.
        nonisolated static func easeInOut(_ x: Double) -> Double {
            if x <= 0 { return 0 }
            if x >= 1 { return 1 }
            func curve(_ s: Double, _ a: Double, _ b: Double) -> Double {
                3 * (1 - s) * (1 - s) * s * a + 3 * (1 - s) * s * s * b + s * s * s
            }
            var low = 0.0, high = 1.0
            for _ in 0..<32 {
                let mid = (low + high) / 2
                if curve(mid, 0.42, 0.58) < x { low = mid } else { high = mid }
            }
            return curve((low + high) / 2, 0, 1)
        }
    }

    init(
        input: @escaping @MainActor (Action) -> Void, follows: Bool = false, letters: Bool = false, color: DeviceColor = .silver, catchesScroll: Bool = true,
        glowFrom: Double? = nil, fingerFrom: Double? = nil, label: LabelGlow? = nil,
        pressed: Zone? = nil, hovered: Zone? = nil, wheelSize: CGFloat = ClickWheel.size,
        buttonRadius: CGFloat = ClickWheel.centerRadius, labelSpots: [Zone: CGPoint] = [:], buttonTint: Color? = nil,
        flat: Flat? = nil, pressAreas: PressAreas = .labels, lean: Lean = Lean(), holdsCenter: Bool = false,
        centerLight: Bool = false
    ) {
        self.centerLight = centerLight
        self.holdsCenter = holdsCenter
        self.flat = flat
        self.pressAreas = pressAreas
        _lean = State(initialValue: lean)  // a snapshot test draws a press or a turn
        self.input = input
        self.follows = follows
        self.letters = letters
        self.wheelSize = wheelSize
        self.buttonRadius = buttonRadius
        self.labelSpots = labelSpots
        self.buttonTint = buttonTint
        self.color = color
        self.catchesScroll = catchesScroll
        self.glowFrom = glowFrom
        self.fingerFrom = fingerFrom
        self.label = label
        _pressed = State(initialValue: pressed)  // a snapshot test draws a pressed button
        _hovered = State(initialValue: hovered)  // and the 3D front's picture the key under the pointer
    }

    /// The parts of the wheel that act as buttons.
    enum Zone {
        case menu, prev, next, play, center

        var action: Action {
            switch self {
            case .menu: .menu
            case .prev: .prev
            case .next: .next
            case .play: .play
            case .center: .select
            }
        }

        /// The action a held key sends (`KeyHold`), or nil for a key that never holds.
        var holdAction: Action? {
            switch self {
            case .menu: .holdHome  // CLA-278
            case .center: .holdCenter  // #809
            case .prev, .next, .play: nil
            }
        }
    }

    static let size: CGFloat = 225
    /// A turn of this many degrees sends one detent. A turn of more than `clickSlop` cancels the click.
    nonisolated static let detent = 24.0
    nonisolated static let clickSlop = 12.0
    /// Every held key fires after this many seconds (`KeyHold`; CLA-278, #809).
    nonisolated static let keyHoldTime = 0.8

    /// The mockup's button rectangles, in the wheel's coordinates.
    private static let zones: [(Zone, CGRect)] = [
        (.menu, CGRect(x: 82.5, y: 4, width: 60, height: 29)),
        (.prev, CGRect(x: 4, y: 92.5, width: 40, height: 40)),
        (.next, CGRect(x: 181, y: 92.5, width: 40, height: 40)),
        (.play, CGRect(x: 87.5, y: 190.4, width: 50, height: 32)),
    ]
    static let centerRadius: CGFloat = 40.8

    /// CLA-202: the classic's label centers, scaled to a wheel of `size` points.
    static func labelSpots(size: CGFloat) -> [Zone: CGPoint] {
        let s = size / ClickWheel.size
        return Dictionary(uniqueKeysWithValues: zones.map { ($0.0, CGPoint(x: $0.1.midX * s, y: $0.1.midY * s)) })
    }

    /// CLA-196: `size` and `centerRadius` are the wheel's; the button rectangles scale with `size`.
    /// CLA-248: with `.quarters`, the whole ring between the center button and the edge presses.
    static func zone(
        at point: CGPoint, size: CGFloat = ClickWheel.size, centerRadius: CGFloat = ClickWheel.centerRadius,
        areas: PressAreas = .labels
    ) -> Zone? {
        let dx = point.x - size / 2, dy = point.y - size / 2
        let r = hypot(dx, dy)
        if r <= centerRadius { return .center }
        if r > size / 2 { return nil }
        switch areas {
        case .quarters:
            return quarter(dx: dx, dy: dy)
        case .labels:
            let s = size / ClickWheel.size
            return zones.first { $0.1.applying(CGAffineTransform(scaleX: s, y: s)).contains(point) }?.0
        }
    }

    /// CLA-248: the ring's quarter at an offset from the wheel's middle (y down, clockwise from
    /// 3 o'clock): next from -45 to 45 degrees, play from 45 to 135, prev from 135 to 225, MENU
    /// from 225 to 315. A diagonal belongs to the quarter that starts there, going clockwise:
    /// 45 is play, 135 prev, 225 MENU, 315 next. The sides are compared, not the angle, so a
    /// diagonal is exact.
    static func quarter(dx: CGFloat, dy: CGFloat) -> Zone {
        if abs(dx) > abs(dy) { return dx > 0 ? .next : .prev }
        if abs(dy) > abs(dx) { return dy > 0 ? .play : .menu }
        switch (dx > 0, dy > 0) {
        case (true, true): return .play
        case (false, true): return .prev
        case (false, false): return .menu
        case (true, false): return .next
        }
    }

    /// The key that a lift presses: the one where the finger came down, if it lifts on the same
    /// key and turned no more than `clickSlop` degrees. A turn that starts on a key (CLA-248: on
    /// the iPhone, anywhere in its quarter) is a turn, not a press.
    static func press(start: Zone?, end: Zone?, moved: Double) -> Zone? {
        guard let start, moved <= clickSlop, end == start else { return nil }
        return start
    }

    /// Clockwise is positive, as on the screen, where y grows downward.
    static func angle(of point: CGPoint, size: CGFloat = ClickWheel.size) -> Double {
        atan2(point.y - size / 2, point.x - size / 2) * 180 / .pi
    }

    private func zone(at point: CGPoint) -> Zone? {
        Self.zone(at: point, size: wheelSize, centerRadius: buttonRadius, areas: pressAreas)
    }
    private func angle(of point: CGPoint) -> Double { Self.angle(of: point, size: wheelSize) }

    private struct Turn {
        var last: Double
        var turned = 0.0
        var moved = 0.0
        /// CLA-239: the first touch event's time, for the iPhone's play log.
        var down = Date()
        /// CLA-370: the turn's angle since the screen began to follow it; nil when it does not.
        var follow: Double?
        /// CLA-370: this touch followed: its late events after the lift send no `.wheel` steps.
        var followed = false
        /// #1491: the turn's whole angle, and where and when `.wheelThumb(.moved)` was last sent.
        var angle = 0.0, mark = 0.0, markedAt = Date.distantPast
    }

    @State private var turn: Turn?
    @State private var pressed: Zone?
    /// CLA-229: the iPhone wheel's lean (`flat` only).
    @State private var lean = Lean()
    /// The last turn event's time, for the band distance's easing.
    @State private var turnAt: Date?
    @State private var hovered: Zone?
    /// CLA-239: the iPhone's press look came from UIKit's touch-down (`touchDown`), so the drag
    /// leaves it alone until it ends. `lifted`: UIKit's lift came first, so the drag's late
    /// events at the lift do not press the look again.
    @State private var touched = false
    /// CLA-249: the firm tap was given for this touch.
    @State private var feltDown = false
    /// CLA-252: the lighter tap was given at this touch's lift.
    @State private var upGiven = false
    @State private var lifted = false
    /// #809: the center holds too (`AppState.centerHoldAdds`, read by the skin); else it is a
    /// button only, as before.
    var holdsCenter = false
    /// The keys that hold now: MENU always (CLA-278), the center only with `holdsCenter`.
    nonisolated static func holdKeys(center: Bool) -> Set<Zone> { center ? [.menu, .center] : [.menu] }
    /// A held key (`KeyHold`), and the timer that fires it.
    @State private var hold = KeyHold()
    @State private var holdTimer: Task<Void, Never>?
    /// This touch started its hold check (`startHold`): the center's drag events have no `turn`
    /// on the Mac, so this marks the first one.
    @State private var holdStarted = false
    @State private var touchedAt = 0.0
    @Environment(\.pocketPreview) private var preview
    @Environment(\.wheelFeel) private var wheelFeel
    @ReduceMotion private var reduceMotion

    /// CLA-119: the app's own device, whose keys the 3D front's picture shows (`WheelLook.live`).
    private var live: Bool { catchesScroll && !preview }

    var body: some View {
        tracked
            .accessibilityElement()
            .accessibilityLabel("Click wheel")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: input(.wheel(1))
                case .decrement: input(.wheel(-1))
                @unknown default: break
                }
            }
            .accessibilityAction(named: "Select") { input(.select) }
            .accessibilityAction(named: "Menu") { input(.menu) }
            .accessibilityAction(named: "Play or pause") { input(.play) }
            .accessibilityAction(named: "Next track") { input(.next) }
            .accessibilityAction(named: "Previous track") { input(.prev) }
    }

    /// The face with its input: scroll, drag, clicks and the pointer.
    private var handled: some View {
        face
            .catchesScroll(catchesScroll) { detent, trackpad in
                input(.wheel(detent))
                input(.inputUsed(trackpad ? .wheelTrackpad : .wheelMouse))  // CLA-97
            }
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { changed($0) }.onEnded { ended($0) })
            .onContinuousHover { phase in
                if case .active(let point) = phase { hovered = zone(at: point) } else { hovered = nil }
            }
    }

    /// CLA-119: `handled`, and the key under the pointer and the pressed key go to `WheelLook.live`.
    private var tracked: some View {
        handled
            .catchesTouches(flat != nil && catchesScroll, down: { touchDown(at: $0) }, up: { touchUp() })
            .onChange(of: hovered) { (_: Zone?, zone: Zone?) in if live { WheelLook.live.hovered = zone } }
            .onChange(of: pressed) { (_: Zone?, zone: Zone?) in if live { WheelLook.live.pressed = zone } }
    }

    /// The wheel, its labels, the lights and the center. CLA-229: the iPhone's leans as one piece.
    @ViewBuilder private var face: some View {
        if flat != nil {
            parts.modifier(WheelTilt(lean: lean, perspective: Flat.perspective * wheelSize / Flat.mockWheel))
        } else {
            parts
        }
    }

    private var parts: some View {
        ZStack(alignment: .topLeading) {
            // Card BL v3: Silver has a light gradient and thin rings; Black is flat #202123. Both
            // have a soft shade at the hole and the rim.
            if let flat {
                FlatRing(flat: flat, size: wheelSize)
            } else {
                Circle()
                    .fill(BL.wheel(black: black))
                    .overlay { Circle().fill(BL.wheelShade(black: black, radius: wheelSize / 2)) }
                    .overlay { Circle().strokeBorder(Color.black.opacity(BL.wheelInnerRing(black: black)), lineWidth: 1) }
                    .background { Circle().fill(Color.black.opacity(BL.wheelRing(black: black))).padding(-0.5) }
                    .frame(width: wheelSize, height: wheelSize)
            }
            if flat != nil {
                // CLA-202 classic feel: the phone's labels scale with its wheel.
                let u = wheelSize / Self.size, g = Flat.glyphScale * u
                key(.menu) { Text("MENU").font(.helvetica(Flat.menuSize * u, weight: .bold)).tracking(Flat.menuTracking * u) }
                key(.prev) { IconView(.prev, width: 19.8 * g, height: 10.2 * g) }
                key(.next) { IconView(.next, width: 19.8 * g, height: 10.2 * g) }
                key(.play) { IconView(.playPause, width: 24.6 * g, height: 9.6 * g) }
            } else {
                key(.menu) { Text("MENU").font(.helvetica(14, weight: .medium)).tracking(0.7) }
                key(.prev) { IconView(.prev, width: 19.8, height: 10.2) }
                key(.next) { IconView(.next, width: 19.8, height: 10.2) }
                key(.play) { IconView(.playPause, width: 24.6, height: 9.6) }
            }
            if let flat {
                // CLA-239 (Jason 00:22 JST 12-13): over the labels, so MENU and the icons darken
                // with the ring; under the finger dot and the center.
                spot(Flat.pressSpot, at: lean.pressSpot, strength: lean.press * flat.spots)
                spot(Flat.turnSpot, at: lean.turnSpot, strength: lean.turn * flat.spots)
            }
            finger.scaleEffect(wheelSize / Self.size).frame(width: wheelSize, height: wheelSize)  // the dot's track scales with the wheel
            center
        }
        .frame(width: wheelSize, height: wheelSize)
    }

    /// CLA-229: a dark spot on the ring toward the lean's side, over the labels (CLA-239).
    private func spot(_ look: (opacity: Double, end: CGFloat), at center: UnitPoint, strength: Double) -> some View {
        let far = hypot(wheelSize * max(center.x, 1 - center.x), wheelSize * max(center.y, 1 - center.y))
        return Circle()
            .fill(RadialGradient(
                colors: [.black.opacity(look.opacity), .black.opacity(0)],
                center: center, startRadius: 0, endRadius: look.end * far))
            .opacity(strength)
            .frame(width: wheelSize, height: wheelSize)
            .allowsHitTesting(false)
    }

    /// The color pick's fingertip dot until the first color step (card BQ, change 287). No light
    /// follows the turn (card AW.1, change 236).
    @ViewBuilder private var finger: some View {
        if let fingerFrom {
            FingerDot(from: fingerFrom)
                .transition(.opacity.animation(.easeOut(duration: ColorPick.fingerOut)))
        }
    }

    private var black: Bool { color == .black }

    /// A key's label: in the classic's rectangle, or CLA-196 centered on the nano's spot.
    @ViewBuilder private func key<Label: View>(_ zone: Zone, @ViewBuilder label: () -> Label) -> some View {
        if let spot = labelSpots[zone] {
            keyLabel(zone, label()).position(spot)
        } else {
            let rect = Self.zones.first { $0.0 == zone }?.1 ?? .zero
            keyLabel(zone, label()).frame(width: rect.width, height: rect.height).offset(x: rect.minX, y: rect.minY)
        }
    }

    /// A key's label at rest, under the pointer or pressed, or glowing for a hint.
    private func keyLabel<Label: View>(_ zone: Zone, _ label: Label) -> some View {
        Group {
            if let glow = self.label, glow.breathes, glow.zones.contains(zone), let flat {
                // First run v2 (spec section 3): the iPhone's tour hints breathe with the center
                // light. When they show and stop is as built.
                PlayHintLabel(from: glow.from, base: flat.label, unit: wheelSize / Self.size, key: "\(zone)", hint: flat.hint, label: label)
            } else if let glow = self.label, glow.zones.contains(zone) {
                GlowingLabel(from: glow.from, label: label)
            } else if let flat {
                // CLA-229: the iPhone's labels never light, except as the first run's opening line
                // passes them.
                OpeningLabel(zone: zone, base: flat.label, unit: wheelSize / Self.size, label: label)
            } else {
                label
                    .foregroundStyle(Color(hex: hovered == zone || pressed == zone ? (black ? 0xbdbdbd : 0x6c7076) : BL.label(black: black)))
            }
        }
    }

    /// Card BL's flat center, its thin ring and its top line. CLA-202: the iPhone's is one color.
    @ViewBuilder private var center: some View {
        if let flat {
            FlatCenter(flat: flat, wheelSize: wheelSize, radius: buttonRadius, down: pressed == .center,
                       glowFrom: glowFrom, centerLight: centerLight)
                .offset(x: wheelSize / 2 - buttonRadius, y: wheelSize / 2 - buttonRadius)
        } else {
            blCenter
        }
    }

    private var blCenter: some View {
        Circle()
            .fill(LinearGradient(stops: BL.center(black: black, down: pressed == .center), startPoint: .top, endPoint: .bottom))
            .overlay { Circle().fill(BL.centerShade(black: black, radius: buttonRadius)) }
            .overlay {
                TopCrescent().fill(Color.black.opacity(BL.centerTopLine(black: black)), style: FillStyle(eoFill: true))
                    .clipShape(Circle())
            }
            .tinted(buttonTint)
            .background { Circle().fill(Color.black.opacity(BL.centerRing(black: black))).padding(-0.5) }
            .frame(width: buttonRadius * 2, height: buttonRadius * 2)
            .background { if let glowFrom { CenterGlow(from: glowFrom, radius: buttonRadius) } }
            .offset(x: wheelSize / 2 - buttonRadius, y: wheelSize / 2 - buttonRadius)
    }

    /// CLA-414: an input of the drag.
    private func send(_ action: Action) {
        if case .wheel = action { WheelAsMain.made.append(ProcessInfo.processInfo.systemUptime) }
        if !WheelAsMain.on, Self.sendsAfterTouch(phone: flat != nil, follows: follows) { Self.afterTouch(action, WheelAsMain.timed(input)) } else { input(action) }
    }

    /// CLA-414: on the iPhone the drag's inputs go out just after the touch event (`afterTouch`). Not in
    /// Cover Flow: it has no rows, and there the wait for the event's own drawing would make each step
    /// about 50 ms late. The Mac sends them at once, as before.
    static func sendsAfterTouch(phone: Bool, follows: Bool) -> Bool { phone && !follows }

    /// CLA-414: steps that reached the store inside the drag's own event left rows of the last step
    /// in a list, over the new ones, on a fast turn. The main run loop runs this as soon as the event's
    /// callout ends, before the next event, first in first out: a press or a lift never comes before a
    /// step of the same touch. The store still gets the time of the event (`InputAge`).
    static func afterTouch(_ action: Action, _ input: @escaping @MainActor (Action) -> Void) {
        let made = ProcessInfo.processInfo.systemUptime
        CFRunLoopPerformBlock(CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue) {
            MainActor.assumeIsolated { InputAge.with(ProcessInfo.processInfo.systemUptime - made) { input(action) } }
        }
        CFRunLoopWakeUp(CFRunLoopGetMain())
    }

    private func changed(_ value: DragGesture.Value) {
        let start = zone(at: value.startLocation)
        guard start != .center else {  // the center button is a button only, as in the mockup
            if !touched { pressed = .center }
            if !touched { feelDown(.center) }  // CLA-249: when UIKit's touch-down did not come
            if !touched, !holdStarted { startHold(on: .center) }  // #809: the Mac, or no UIKit down
            hold.move(to: zone(at: value.location), moved: 0)  // #809: off the center ends it
            if flat != nil, turn == nil {  // CLA-239: its time, for the play log's down and up lines
                turn = Turn(last: 0, down: value.time)
                PlayLog.shared.add("wheel down center, event \(Self.age(of: value)) ms old")
            }
            return
        }
        if turn == nil, !touched {
            startHold(on: start)  // CLA-278: the Mac's mouse press, or a touch with no UIKit down
            pressed = start
            if flat != nil, start != nil { withAnimation(Flat.down) { lean = .press(at: value.startLocation, size: wheelSize) } }
            feelDown(start)  // CLA-249: when UIKit's touch-down did not come
            // CLA-239: does a press reach the tip on the phone, and how late does the first event
            // come? (The play log is off on the Mac.)
            if flat != nil {
                PlayLog.shared.add("wheel down \(start.map { "\($0)" } ?? "none") lean \(lean.degrees), event "
                    + "\(Self.age(of: value)) ms old, moved \(Int(hypot(value.translation.width, value.translation.height))) pt")
            }
        }
        if flat != nil, !lifted,
           lean.turn > 0 || hypot(value.translation.width, value.translation.height) > Flat.turnStart * wheelSize / Flat.mockWheel {
            if lean.turn == 0, let t = turn {  // CLA-239: the press became a turn
                PlayLog.shared.add("wheel turn starts \(Int(value.time.timeIntervalSince(t.down) * 1000)) ms after down")
            }
            // CLA-229: a turn: the wheel follows the finger. Wheel band (12-18): in the same frame
            // around the wheel; the shade's distance eases toward the finger's band.
            let turning = lean.turn > 0
            let dt = turning ? value.time.timeIntervalSince(turnAt ?? value.time) : 0
            let next = Lean.turn(at: value.location, size: wheelSize,
                                 band: TurnBand.next(turning ? lean.band : nil, reach: Lean.toward(value.location, size: wheelSize).2, dt: dt))
            turnAt = value.time
            withAnimation(Self.turnAnimation(turning: turning)) { lean = next }
        }
        var t = turn ?? Turn(last: angle(of: value.startLocation), down: value.time)
        let now = angle(of: value.location)
        var delta = now - t.last
        if delta > 180 { delta -= 360 }
        if delta < -180 { delta += 360 }
        t.last = now
        t.turned += delta
        t.moved += abs(delta)
        t.angle += delta
        if letters && !lifted && LetterThumb.moved(to: t.angle, from: t.mark, since: value.time.timeIntervalSince(t.markedAt)) {
            (t.mark, t.markedAt) = (t.angle, value.time)  // before this event's steps
            send(.wheelThumb(.moved))
        }
        if Self.followsTurn(follows: follows, phone: flat != nil, reduceMotion: reduceMotion, turning: lean.turn > 0) {
            // CLA-370: from the moment the press became a turn, the strip follows its angle. The
            // input count goes on per 24 degrees, as the wheel's steps.
            if t.follow == nil { t.follow = 0; t.turned = 0; t.followed = true } else { t.follow = (t.follow ?? 0) + delta }
            while t.turned >= Self.detent { t.turned -= Self.detent; send(.inputUsed(.wheelDrag)) }
            while t.turned <= -Self.detent { t.turned += Self.detent; send(.inputUsed(.wheelDrag)) }
            send(.wheelFollow(turned: t.follow ?? 0))
        } else {
            if t.follow != nil { t.follow = nil; send(.wheelFollowEnd) }  // the screen no longer follows
            if t.followed { t.turned = 0 }  // a followed touch sends no steps after it
            while t.turned >= Self.detent { t.turned -= Self.detent; send(.wheel(1)); send(.inputUsed(.wheelDrag)) }
            while t.turned <= -Self.detent { t.turned += Self.detent; send(.wheel(-1)); send(.inputUsed(.wheelDrag)) }
        }
        if t.moved > Self.clickSlop { pressed = nil }
        hold.move(to: lean.turn > 0 ? nil : zone(at: value.location), moved: t.moved)  // CLA-278: a turn ends it
        turn = t
    }

    /// A touch on a key that holds (`holdKeys`) starts the hold's timer. It fires the key's
    /// `holdAction` once, while the finger is still down on the key and has not turned.
    private func startHold(on zone: ClickWheel.Zone?) {
        holdTimer?.cancel()
        holdStarted = true
        hold.down(on: zone, at: ProcessInfo.processInfo.systemUptime, keys: Self.holdKeys(center: holdsCenter))
        guard hold.key != nil else { holdTimer = nil; return }
        holdTimer = Task { @MainActor in
            try? await Task.sleep(for: .seconds(Self.keyHoldTime))
            guard !Task.isCancelled, let key = hold.due(at: ProcessInfo.processInfo.systemUptime), let action = key.holdAction else { return }
            input(action)
        }
    }

    /// CLA-239 (Jason: the wheel tilts the moment the finger touches, and bounces back at the
    /// lift): the iPhone's press look from UIKit's touch-down, before the drag's first event.
    /// CLA-249: the firm tap, at most once per touch, and only for a touch on the wheel.
    private func feelDown(_ zone: Zone?) {
        guard Self.feelsDown(zone, felt: feltDown) else { return }
        feltDown = true
        wheelFeel?.down()
    }

    /// CLA-249: whether a touch that starts on `zone` gives the firm tap now: on the ring or the
    /// center, and not yet given for this touch.
    static func feelsDown(_ zone: Zone?, felt: Bool) -> Bool { zone != nil && !felt }

    /// CLA-252 (Jason 16:02 JST 12-13): the lighter tap comes at the finger's real lift, for a
    /// press and for a turn alike: once per touch, and only after a firm tap.
    static func upAtLift(felt: Bool, given: Bool) -> Bool { felt && !given }

    /// CLA-252: the lighter tap at the lift. UIKit's lift (`touchUp`) comes first; the drag's
    /// end gives it when UIKit's did not come.
    private func liftTap() {
        guard Self.upAtLift(felt: feltDown, given: upGiven) else { return }
        upGiven = true
        wheelFeel?.lift()
    }

    private func touchDown(at point: CGPoint) {
        touched = true
        lifted = false
        touchedAt = ProcessInfo.processInfo.systemUptime
        let zone = zone(at: point)
        pressed = zone
        if let zone, zone != .center { withAnimation(Flat.down) { lean = .press(at: point, size: wheelSize) } }
        feltDown = false  // a new touch
        upGiven = false
        feelDown(zone)  // CLA-249: the firm tap, center included
        startHold(on: zone)  // CLA-278
        if letters { send(.wheelThumb(.down)) }  // #1491
        PlayLog.shared.add("wheel touch down \(zone.map { "\($0)" } ?? "none")")
    }

    /// CLA-239: the lift: the look springs back at once. The drag's end still sends the action.
    /// CLA-370: whether this turn moves the screen by its angle (`.wheelFollow`): the phone's
    /// wheel, on a screen that follows, once a press became a turn, and not with Reduce Motion.
    static func followsTurn(follows: Bool, phone: Bool, reduceMotion: Bool, turning: Bool) -> Bool {
        follows && phone && !reduceMotion && turning
    }

    /// CLA-370: the thumb's lift ends the follow: the strip glides to its middle cover.
    private func endFollow() {
        guard turn?.follow != nil else { return }
        turn?.follow = nil
        send(.wheelFollowEnd)
    }

    private func touchUp() {
        guard touched, !lifted else { return }
        lifted = true
        endFollow()  // CLA-370: at the real lift
        if letters { send(.wheelThumb(.lifted)) }  // #1491
        hold.release()  // CLA-278: a lift before the time is a short press
        liftTap()  // CLA-252: at the real lift, press or turn
        pressed = nil
        withAnimation(Flat.release) { lean = lean.rest }
        PlayLog.shared.add("wheel touch up after \(Int((ProcessInfo.processInfo.systemUptime - touchedAt) * 1000)) ms")
    }

    /// CLA-239: how old the event is, in ms. On iOS the gesture's time is the event's time
    /// since the system started, kept as a date from 2001, so it is measured on that clock.
    private static func age(of value: DragGesture.Value) -> Int {
        Int((ProcessInfo.processInfo.systemUptime - value.time.timeIntervalSinceReferenceDate) * 1000)
    }

    private func ended(_ value: DragGesture.Value) {
        let start = zone(at: value.startLocation)
        if flat != nil, let turn {  // CLA-239
            PlayLog.shared.add("wheel up \(start.map { "\($0)" } ?? "none") after \(Int(value.time.timeIntervalSince(turn.down) * 1000)) ms, moved \(Int(turn.moved)) deg")
        }
        liftTap()  // CLA-252: here only when UIKit's lift did not come
        holdTimer?.cancel()
        holdTimer = nil
        holdStarted = false
        endFollow()  // CLA-370: when UIKit's lift did not come
        if letters { send(.wheelThumb(.lifted)) }  // #1491: also after a step that came after UIKit's lift
        let held = hold.lift()  // the lift after a fired hold sends nothing (CLA-278, #809)
        if !held, let key = Self.press(start: start, end: zone(at: value.location), moved: turn?.moved ?? 0) { send(key.action) }
        turn = nil
        pressed = nil
        touched = false
        lifted = false
        feltDown = false
        upGiven = false
        if flat != nil, lean != lean.rest { withAnimation(Flat.release) { lean = lean.rest } }
    }
}

/// CLA-229: the iPhone wheel's tip: a turn about the axis across `lean`'s direction, so that
/// side goes away from the eye, seen with `perspective` points of depth, and a scale. Drawing
/// only: no layout changes.
struct WheelTilt: GeometryEffect {
    var tx: CGFloat, ty: CGFloat, scale: CGFloat
    let perspective: CGFloat

    init(lean: ClickWheel.Lean, perspective: CGFloat) {
        tx = lean.dx * lean.degrees
        ty = lean.dy * lean.degrees
        scale = lean.scale
        self.perspective = perspective
    }

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat> {
        get { AnimatablePair(AnimatablePair(tx, ty), scale) }
        set { tx = newValue.first.first; ty = newValue.first.second; scale = newValue.second }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let degrees = hypot(tx, ty)
        guard degrees > 0.0001 || scale != 1 else { return ProjectionTransform() }
        var t = CATransform3DMakeTranslation(-size.width / 2, -size.height / 2, 0)
        if degrees > 0.0001 {
            // Turning about (-y, x) by a positive angle sends the (x, y) side away (y grows down).
            t = CATransform3DConcat(t, CATransform3DMakeRotation(degrees * .pi / 180, -ty / degrees, tx / degrees, 0))
        }
        t = CATransform3DConcat(t, CATransform3DMakeScale(scale, scale, 1))
        var eye = CATransform3DIdentity
        eye.m34 = -1 / perspective
        t = CATransform3DConcat(t, eye)
        t = CATransform3DConcat(t, CATransform3DMakeTranslation(size.width / 2, size.height / 2, 0))
        return ProjectionTransform(t)
    }
}

/// A wheel label that a first-time hint lights (card BA, change 151): solid soft blue #3f8de0
/// with a #5aa3f0 glow in three layers, 95%, 65% and 40% (change 205): the mock's drop-shadow
/// 4/10/18 px = radius 2/5/9. Only the glow pulses (CLA-86): its radii and opacities scale with
/// `LabelGlow.strength`, so there is no glow at the start of each 2.4 s pulse. With Reduce
/// Motion, the glow stays full.
private struct GlowingLabel<Label: View>: View {
    let from: Double
    let label: Label
    @ReduceMotion private var reduceMotion
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval

    var body: some View {
        TimelineView(.animation(minimumInterval: effectInterval ?? 1.0 / 30, paused: reduceMotion || fixedTime != nil)) { context in
            let t = (fixedTime ?? context.date.timeIntervalSinceReferenceDate) - from
            let p = reduceMotion ? 1 : ClickWheel.LabelGlow.strength(at: t)
            label
                .foregroundStyle(Color(hex: 0x3f8de0))
                .shadow(color: Color(hex: 0x5aa3f0, opacity: 0.95 * p), radius: 2 * p)
                .shadow(color: Color(hex: 0x5aa3f0, opacity: 0.65 * p), radius: 5 * p)
                .shadow(color: Color(hex: 0x5aa3f0, opacity: 0.4 * p), radius: 9 * p)
        }
        .allowsHitTesting(false)
    }
}

extension View {
    /// CLA-196: the view times `tint`, or the view as it is with no tint.
    @ViewBuilder func tinted(_ tint: Color?) -> some View {
        if let tint { colorMultiply(tint) } else { self }
    }
}

/// CLA-414, check only, never to merge: the drag sends its inputs inside the touch event, as on main.
@MainActor public enum WheelAsMain {
    public static var on = false
    /// From the drag's event to the store, in ms.
    public static var waits: [Double] = []
    /// When the finger made each wheel step (`systemUptime`), in both ways.
    public static var made: [Double] = []
    static func timed(_ input: @escaping @MainActor (Action) -> Void) -> @MainActor (Action) -> Void {
        let from = ProcessInfo.processInfo.systemUptime
        return { waits.append((ProcessInfo.processInfo.systemUptime - from) * 1000); input($0) }
    }
}
