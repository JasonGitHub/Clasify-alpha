import ClasifyCore
import SwiftUI

/// CLA-455 (Jason's BUILD OK 15:03 JST 12-31; Designer 3's hold-switch/spec.md): the iPhone body's
/// hold switch, above the screen at the left. Right is on and shows orange; left is off. CLA-461
/// (Jason 22:11 JST 12-31): only a slide changes it, never a tap. A touch on it lights the dark
/// screen, and a slide in that same touch turns hold off. In a drag, hold changes when the slider
/// reaches an end, with the finger still down, and changes back at the other end; let go part way,
/// the slider goes to the nearer end. CLA-466: a tap moves it a little and back (`Nudge`). All its
/// numbers are here, in points at 100 % from the slot's top left. The pictures are Designer 3's parts, 6 px per point.
struct HoldSwitch: View {
    /// What the body needs to draw it. Nil in `PhoneBody`: no switch, and nothing else moves.
    struct Setting {
        var on: Bool
        /// A finger came down on it: once for each touch, before its first `send`.
        var touch: @MainActor () -> Void
        /// CLA-466: the finger lifted and had not moved, or it began to move: one of them for each touch.
        var tap: @MainActor () -> Void
        var slide: @MainActor () -> Void
        /// The person moved it to the other end: once for each change.
        var send: @MainActor (Bool) -> Void
    }

    // `nonisolated`: `Drag` and `Place` are plain values, and a view's statics are main actor.
    nonisolated static let slot = CGSize(width: 68, height: 20)
    nonisolated static let travel: CGFloat = 11
    /// A finger that moved less than this is a tap: the slider does not follow it yet.
    nonisolated static let tapSlop: CGFloat = 3
    /// The touch area, from the slot's top left.
    nonisolated static let touch = CGRect(x: -12, y: -14, width: 122, height: 48)
    /// The screen's border, `PhoneBezel.blackWidth` (a test checks it): the touch area ends there.
    nonisolated static let border: CGFloat = 5

    let setting: Setting
    let look: Look
    let place: Place
    /// The finger on it, from its first touch to its lift.
    @State private var drag: Drag?
    /// Goes back to false on a lift and on a touch that iOS takes away, which has no `onEnded`.
    @GestureState private var touching = false
    /// One more for each tap: each starts the slider's small move again.
    @State private var taps = 0
    /// The last touch was a tap: a slide ends the move.
    @State private var nudges = false
    @Environment(\.holdNudgeTime) private var fixedNudge

    var body: some View {
        let t = drag?.t ?? (setting.on ? 1 : 0)
        ZStack(alignment: .topLeading) {
            NudgeClock(taps: taps) { time in
                Parts(t: t, nudge: nudge(at: time), look: look, word: place.word)
                    .animation(drag?.moved == true ? nil : .timingCurve(0.3, 0.7, 0.4, 1, duration: 0.13), value: t)
            }
            .scaleEffect(place.scale, anchor: .topLeading)
            .offset(x: place.slot.minX, y: place.slot.minY)
            .allowsHitTesting(false)
            Color.clear
                .contentShape(Rectangle())
                .frame(width: place.touch.width, height: place.touch.height)
                .gesture(gesture)
                .offset(x: place.touch.minX, y: place.touch.minY)
        }
        .onChange(of: touching) { _, touching in
            if !touching { drag = nil }
        }
    }

    private func nudge(at time: Double) -> CGFloat? {
        if let fixedNudge { return Nudge.shift(at: fixedNudge, on: setting.on) }
        return nudges ? Nudge.shift(at: time, on: setting.on) : nil
    }

    private var gesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($touching) { _, touching, _ in touching = true }
            .onChanged { value in
                if drag == nil { setting.touch() }
                move(value)
            }
            .onEnded { value in
                var last = move(value)
                let change = last.lift()
                drag = nil
                if !last.moved {
                    nudges = true
                    taps += 1
                    setting.tap()
                }
                if let change { setting.send(change) }
            }
    }

    /// Moves the slider with the finger, and sends the end it reaches.
    @discardableResult private func move(_ value: DragGesture.Value) -> Drag {
        var next = drag ?? Drag(from: setting.on)
        let change = next.move(to: value.translation.width / place.scale)
        if next.moved && drag?.moved != true {
            nudges = false
            setting.slide()
        }
        drag = next
        if let change { setting.send(change) }
        return next
    }

    /// A finger on the switch.
    struct Drag: Equatable {
        /// The end where it began.
        let from: Bool
        /// Hold now: the end that it last reached.
        private(set) var on: Bool
        /// The slider's place: 0 is off, 1 is on.
        private(set) var t: CGFloat
        private(set) var moved = false

        init(from: Bool) {
            (self.from, on) = (from, from)
            t = from ? 1 : 0
        }

        /// `x`: how far the finger is from its first touch, in points at 100 %. Returns the end that
        /// the slider reached now, nil when hold does not change.
        mutating func move(to x: CGFloat) -> Bool? {
            if abs(x) >= HoldSwitch.tapSlop { moved = true }
            guard moved else { return nil }
            t = min(max((from ? 1 : 0) + x / HoldSwitch.travel, 0), 1)
            return t == 1 ? change(to: true) : t == 0 ? change(to: false) : nil
        }

        /// The finger lifts: a tap changes nothing, and a drag that ends part way goes to the nearer end.
        mutating func lift() -> Bool? { moved ? change(to: t >= 0.5) : nil }

        private mutating func change(to end: Bool) -> Bool? {
            guard end != on else { return nil }
            on = end
            return end
        }
    }

    /// CLA-466 (Designer 3's tap-hint.md): a tap moves the slider toward the other end and back, with one
    /// small bounce. Hold does not change.
    enum Nudge {
        static let out = 0.14, back = 0.2, bounce = 0.12
        static let length = out + back + bounce

        /// How far the slider is from its end `time` seconds after the lift, in points at 100 %.
        static func place(at time: Double) -> CGFloat {
            if time <= 0 || time >= length { return 0 }
            if time < out { return 4.5 * (1 - pow(1 - time / out, 2.4)) }
            if time < out + back { return 4.5 * (1 - pow((time - out) / back, 2.2)) }
            let u = (time - out - back) / bounce
            return 0.3 * 4 * u * (1 - u)
        }

        /// The same, to the right (off) or to the left (on). Nil: no move, the switch is drawn as at rest.
        static func shift(at time: Double, on: Bool) -> CGFloat? {
            time < 0 || time > length - 0.001 ? nil : on ? -place(at: time) : place(at: time)
        }

        /// Where the floor of the hole covers the orange, from the slot's left, with the slider `x` from
        /// it: orange shows only where the slider has left, not above, below or at its round end.
        static func cover(slider x: CGFloat) -> CGFloat { min(x + 2.1, max(0, (x - 0.4) * 2.2)) }
    }

    /// Gives its content the time since the last tap, frame by frame, and then stays at the move's end.
    /// Each tap starts it again at 0.
    struct NudgeClock<Content: View>: View {
        let taps: Int
        @ViewBuilder let content: (Double) -> Content

        var body: some View {
            KeyframeAnimator(initialValue: Nudge.length, trigger: taps, content: content) { _ in
                KeyframeTrack {
                    MoveKeyframe(0.0)
                    LinearKeyframe(Nudge.length, duration: Nudge.length)
                }
            }
        }
    }

    /// The switch's material: the shell's.
    enum Look: String, CaseIterable, Sendable {
        case invisible, black, silver, white

        init(_ shell: BuildParts.Shell) {
            self = switch shell {
            case .black: .invisible
            case .white: .white
            case .graphite: .black
            case .silver: .silver
            }
        }

        /// The name of its orange picture. Silver has its own (CLA-465, Jason "Build" 15:07 JST 01-01), and White
        /// takes it (CLA-467).
        var orange: String { self == .silver || self == .white ? "orange-silver" : "orange" }

        /// The color of the word HOLD.
        var word: UInt32 {
            switch self {
            case .invisible: 0x77777b
            case .black: 0xa9aaae
            case .silver: 0xa5a5a5
            case .white: 0xb4b6b8
            }
        }
    }

    /// Where it is on a phone, in the phone's points.
    struct Place: Equatable {
        /// The slot, and the switch's size (1 is 100 %).
        let slot: CGRect, scale: CGFloat
        /// The touch area, which ends at the phone's top and at the screen's border.
        let touch: CGRect
        /// The word HOLD: how far after the slot, and how much larger its letters are. Nil: no word.
        struct Word: Equatable {
            var gap: CGFloat = 8, letters: CGFloat = 1
        }
        let word: Word?

        /// A row of the spec's table: the phone it was drawn for, by width.
        private struct Row {
            let phone: CGFloat, left: CGFloat, center: CGFloat, scale: CGFloat
            var word = Word()
        }
        private static let proMax = Row(phone: 440, left: 42, center: 32, scale: 1)
        private static let pro = Row(phone: 402, left: 33.5, center: 31.7, scale: 0.914)
        private static let notch = Row(phone: 390, left: 21.7, center: 23.4, scale: 0.84, word: Word(gap: 5.5))
        private static let homeButton = Row(phone: 375, left: 31, center: 15.6, scale: 0.852, word: Word(letters: 1.12))
        private static let duo = Row(phone: 466, left: 78.4, center: 21, scale: 0.88, word: Word(letters: 1.1))

        /// `screen` is `PhoneLook.screen`. Another width takes the row of its kind of phone, in scale
        /// with the width. An iPhone with an island has the larger safe area at the top: 0.137 of
        /// its width or more, and one with a notch 0.133 or less. `wordBesideNotch`: the phone's notch
        /// leaves room for the word (`NotchRoom`).
        init(size: CGSize, safe: EdgeInsets, short: Bool, screen: CGRect, wordBesideNotch: Bool) {
            let notched = !short && safe.bottom > 0 && safe.top < 0.135 * size.width
            let row = if short { Self.duo } else if safe.bottom == 0 { Self.homeButton } else if notched { Self.notch }
                else if size.width > (Self.pro.phone + Self.proMax.phone) / 2 { Self.proMax } else { Self.pro }
            let k = size.width / row.phone, scale = row.scale * k
            let slot = CGRect(x: row.left * k, y: row.center * k - HoldSwitch.slot.height * scale / 2,
                              width: HoldSwitch.slot.width * scale, height: HoldSwitch.slot.height * scale)
            let area = CGRect(x: slot.minX + HoldSwitch.touch.minX * scale, y: slot.minY + HoldSwitch.touch.minY * scale,
                              width: HoldSwitch.touch.width * scale, height: HoldSwitch.touch.height * scale)
            let top = max(area.minY, 0), bottom = min(area.maxY, screen.minY - HoldSwitch.border)
            (self.slot, self.scale) = (slot, scale)
            touch = CGRect(x: area.minX, y: top, width: area.width, height: max(bottom - top, 0))
            word = notched && !wordBesideNotch ? nil : row.word
        }
    }

    /// The parts at 100 %, with the slider at `t`, moved by `nudge` points during a tap's move.
    struct Parts: View, Animatable {
        var t: CGFloat
        var nudge: CGFloat?
        let look: Look
        let word: Place.Word?

        // `Animatable` is nonisolated while `View` is on the main actor. `t` is a plain number in a
        // value type, so reading and writing it from any isolation is safe.
        nonisolated var animatableData: CGFloat {
            get { t }
            set { t = newValue }
        }

        var body: some View {
            ZStack(alignment: .topLeading) {
                Picture(name: "slot-\(look.rawValue)", size: CGSize(width: 76, height: 28)).offset(x: -4, y: -4)
                ZStack(alignment: .topLeading) {
                    orange
                    Picture(name: "slider-\(look.rawValue)", size: CGSize(width: 64, height: 27))
                        .offset(x: -3.5 + HoldSwitch.travel * t + (nudge ?? 0), y: -3.5)
                }
                .frame(width: HoldSwitch.slot.width, height: HoldSwitch.slot.height, alignment: .topLeading)
                .clipShape(Capsule())
                if let word {
                    Letters().stroke(Color(hex: look.word), lineWidth: Letters.line)
                        .frame(width: Letters.size.width, height: Letters.size.height)
                        .scaleEffect(word.letters, anchor: .leading)
                        .offset(x: HoldSwitch.slot.width + word.gap, y: (HoldSwitch.slot.height - Letters.size.height) / 2)
                }
            }
            .frame(width: HoldSwitch.slot.width, height: HoldSwitch.slot.height, alignment: .topLeading)
        }

        @ViewBuilder private var orange: some View {
            let picture = Picture(name: look.orange, size: CGSize(width: 76, height: 28)).offset(x: -4, y: -4)
            if let nudge {
                let cover = Nudge.cover(slider: HoldSwitch.travel * t + nudge)
                picture
                    .frame(width: HoldSwitch.slot.width, height: HoldSwitch.slot.height, alignment: .topLeading)
                    .mask { Uncovered(from: cover).fill(style: FillStyle(eoFill: true)) }
                    .opacity(cover > 0 ? 1 : 0)
            } else {
                picture.opacity(min(1, t * 6))
            }
        }
    }

    /// The slot without a slot-sized capsule that starts at `from`.
    private struct Uncovered: Shape {
        let from: CGFloat

        nonisolated func path(in rect: CGRect) -> Path {
            var path = Path(rect)
            path.addPath(Capsule().path(in: rect.offsetBy(dx: from, dy: 0)).intersection(Path(rect)))
            return path
        }
    }

    /// One of the parts' pictures, drawn smaller than its pixels on every phone.
    private struct Picture: View {
        let name: String, size: CGSize

        var body: some View {
            if let picture = HoldSwitch.pictures[name] {
                Image(platformImage: picture).resizable().interpolation(.high)
                    .frame(width: size.width, height: size.height)
            }
        }
    }

    /// Read once. A picture is missing only if the package was built without it.
    @MainActor static let pictures: [String: PlatformImage] = {
        let names = Set(Look.allCases.flatMap { ["slot-\($0.rawValue)", "slider-\($0.rawValue)", $0.orange] })
        return names.reduce(into: [:]) { all, name in
            all[name] = Bundle.module.url(forResource: "hold-\(name)", withExtension: "png").flatMap { PlatformImage.png(at: $0) }
        }
    }()

    /// HOLD, the spec's path: strokes of 1.6 points, 7 high.
    struct Letters: Shape {
        static let line: CGFloat = 1.6
        static let size = CGSize(width: 24.6, height: 7)

        nonisolated func path(in rect: CGRect) -> Path {
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x + 0.2, y: y) }  // the ink starts at 0
            var path = Path()
            path.move(to: p(0.6, 0)); path.addLine(to: p(0.6, 7))
            path.move(to: p(4.7, 0)); path.addLine(to: p(4.7, 7))
            path.move(to: p(0.6, 3.35)); path.addLine(to: p(4.7, 3.35))
            path.addEllipse(in: CGRect(origin: p(9.5 - 2.75, 3.5 - 3.02), size: CGSize(width: 5.5, height: 6.04)))
            path.move(to: p(14.35, 0)); path.addLine(to: p(14.35, 6.4)); path.addLine(to: p(17.4, 6.4))
            path.move(to: p(19.2, 0.6)); path.addLine(to: p(19.2, 6.4)); path.addLine(to: p(20.3, 6.4))
            path.addCurve(to: p(23.6, 3.45), control1: p(22.4, 6.4), control2: p(23.6, 5.35))
            path.addCurve(to: p(20.4, 0.6), control1: p(23.6, 1.55), control2: p(22.4, 0.6))
            path.closeSubpath()
            return path
        }
    }
}

/// CLA-455 (Designer 3, 12-31): which phones with a notch have room for the word HOLD beside it.
/// The XR, XS, 11 and 12 families have the wide notch, and a 12 has the size and the safe area of a
/// 13, so only the model tells. A model that is not here gets no word: better than a cut one.
enum NotchRoom {
    /// iPhone 13 Pro, 13 Pro Max, 13, 14, 14 Plus, 16e and 17e. Not the 13 mini: at its size the word
    /// ends at the notch's edge.
    static let models: Set<String> = ["iPhone14,2", "iPhone14,3", "iPhone14,5", "iPhone14,7", "iPhone14,8", "iPhone17,5", "iPhone18,5"]

    static let here = models.contains(model)

    /// The model's name, as "iPhone17,5". The Simulator says which phone it plays.
    private static var model: String {
        if let played = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] { return played }
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }
}

private struct HoldNudgeTimeKey: EnvironmentKey {
    static let defaultValue: Double? = nil
}

private struct WordBesideNotchKey: EnvironmentKey {
    static let defaultValue = NotchRoom.here
}

extension EnvironmentValues {
    /// CLA-466, for picture tests: the tap's move stands still at this time.
    var holdNudgeTime: Double? {
        get { self[HoldNudgeTimeKey.self] }
        set { self[HoldNudgeTimeKey.self] = newValue }
    }
    /// CLA-455: this phone's notch leaves room for HOLD. A picture test gives its phone's own.
    var wordBesideNotch: Bool {
        get { self[WordBesideNotchKey.self] }
        set { self[WordBesideNotchKey.self] = newValue }
    }
}
