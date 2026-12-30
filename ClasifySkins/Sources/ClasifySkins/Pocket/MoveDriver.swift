import ClasifyCore
import SwiftUI

/// Move-120 plan 3 (CTO-approved 12-19): on the iPhone a screen move that SwiftUI animates is
/// drawn at 60 Hz whatever the app asks (build 135: "drawn steps 16" of ~35 link ticks), while a
/// view the app changes on each display link tick is drawn at 120 ("our clock steps 32-35").
/// So with a driver, the push, the pop and the whole-screen moves (doors too) take their place
/// from the app's own clock: the phone sets `now` on each display link tick, and the skin turns
/// the time into the place with the curve it uses today. Without a driver (the Mac, previews,
/// tests) nothing changes.
///
/// The driver holds plain times, in seconds on one clock (the phone: `CACurrentMediaTime`).
@MainActor @Observable public final class MoveDriver {
    /// The moves and the time, as one value: `MoveClockEnvironment` passes it down in the
    /// environment, so the transitions read only the environment (probe on #1053).
    public private(set) var clock = MoveClock()
    static let keep = MoveClock.keep

    public init() {}

    /// Flow glide 120, 60 Hz fault (build 140): the Cover Flow strip moves on this clock only
    /// while the screen draws above 60 Hz (`Features.stripOnClock`); the phone sets it at start
    /// and when Low Power Mode turns on or off. False: the strip moves as on 139. The screen moves
    /// stay on the clock either way. Observed: the strip changes its way when it does.
    public var stripClock = true

    /// A move began: the phone starts its display link and its no-tick watch (`check`).
    @ObservationIgnored public var onBegin: (@MainActor () -> Void)?
    /// The time of the last begin or tick, for `check`. Not observed: it draws nothing.
    @ObservationIgnored private var heard = 0.0
    /// A running move that hears no tick for this long ends at its end place (CTO 12-19: no
    /// stuck screen when the link stops, the app leaves the front or the main thread stalls).
    public static let stall = 0.1

    /// #1459: the move that opened the doors last (`PocketScreen.doorsMenu`). Not observed: a
    /// screen that reads it does not run again on each tick.
    @ObservationIgnored private(set) var doorsOpening = -1

    var moves: [MoveClock.Move] { clock.moves }
    public var now: Double { clock.now }

    /// True while a move begun so far is not at its end yet, or a hold (`hold(until:)`) lasts.
    public var running: Bool {
        heldUntil > clock.now || clock.moves.contains { !$0.done && ($0.pending || $0.start + $0.length > clock.now) }
    }

    /// Flow glide 120: the Cover Flow strip moves on this clock too (thumb follow, coast, glide),
    /// for a time no move length gives. Its time is not kept: the strip renews the hold at each
    /// change of its motion, and the glide probe keeps the link on while the strip draws frames.
    @ObservationIgnored private var heldUntil = 0.0

    /// Flow glide 120: the clock ticks until `time` at least (the strip began to move). Apart from
    /// the moves: `check` and `finish` end moves only, and a hold never moves the time.
    public func hold(until time: Double) {
        guard time > heldUntil else { return }
        heldUntil = time
        onBegin?()
    }

    /// The screen move `seq` (`AppState.navSeq`) of `length` seconds on `curve` began at `at`.
    /// The skin gives the move's own curve (`PocketScreen.moveCurve`), so a screen that leaves
    /// moves on the new move's curve, as SwiftUI's animation did.
    /// CLA-375: with `pending`, the move waits for SwiftUI's first animated frame (`started`),
    /// so the slide starts and ends with the parts SwiftUI animates (the list box width, the
    /// sides' `moving`, the parts that stay). Build 145: SwiftUI's first frame came about 40 ms
    /// after the state change. A pending move with no first frame starts at the first tick
    /// `stall` seconds after its begin (`tick`).
    /// CLA-375 part 2: `forward` is the move's way (`AppState.navForward`), so a screen still
    /// coming in keeps its own way when the next move goes the other way.
    /// #1459: `doors` is the move's kind (`AppState.navMove` is `.doors`), kept the same way.
    /// `whole`: it moves the whole screen, not the list alone. `slides`: it is a push or a pop, so it
    /// moves the screens beside it too (`MoveClock.rest`, `gone`).
    public func begin(seq: Int, length: Double, curve: UnitCurve?, at: Double, pending: Bool = false,
                      forward: Bool = true, doors: Bool = false, whole: Bool = false, slides: Bool = true) {
        clock.begin(seq: seq, length: length, curve: curve, at: at, pending: pending, forward: forward,
                    doors: doors, whole: whole, slides: slides && !doors)
        if doors && forward { doorsOpening = seq }
        heard = at
        onBegin?()
    }

    /// CLA-375: SwiftUI drew the first frame of move `seq` at `at`. `part` is the probe's measure
    /// (0...1 of the time, curve undone). The move starts at the smaller of it and its own time since
    /// its begin (`MoveClock.start`). Build 152: a single move's probe said 0.12 where the time said
    /// 0.35 (SwiftUI's animation starts at its first frame); after a cut move the probe said 0.56
    /// where the time said 0.01 (the cut move's animation still runs in the probe).
    public func started(seq: Int, at: Double, part: Double = 0) {
        guard let start = clock.start(seq: seq, at: at, part: part) else { return }
        PlayLog.shared.add("move start: waited \(Int((start.waited * 1000).rounded())) ms for the first frame, "
                           + "part from value \(Self.two(start.fromValue)), from time \(Self.two(start.fromTime)), "
                           + "used \(Self.two(start.used))")
    }

    private static func two(_ x: Double) -> String { String(format: "%.2f", x) }

    /// A display link tick at `time`.
    /// `period`: the link's frame time then (root fix: the frame grid for `FlowClockReader`).
    public func tick(at time: Double, period: Double = 0) {
        heard = max(heard, time)
        if time > clock.now { clock.now = time }
        if period > 0 { clock.period = period }
        // CLA-375: a pending move with no first frame for `stall` seconds starts now.
        if clock.startStalled(at: time, after: Self.stall) { PlayLog.shared.add("move start: started at stall") }
    }

    /// The phone's watch, at `time`: a running move that heard no begin or tick for `stall`
    /// seconds ends now (`finish`). True while a move still runs.
    @discardableResult
    public func check(at time: Double) -> Bool {
        guard running else { return false }
        guard time - heard <= Self.stall else {
            finish()
            return false
        }
        return true
    }

    /// Every move begun so far is at its end: for the move's end, the app leaving the front, or
    /// a link that stopped. A move never stays part way.
    /// The clock's time stays where it is (Codex on #1053): a move begun next starts at its start.
    public func finish() {
        clock.finish()
    }

    public func progress(entering seq: Int) -> Double { clock.progress(entering: seq) }
    public func progress(leaving seq: Int) -> Double { clock.progress(leaving: seq) }
}

/// Move-120 plan 3: the move clock's value: the moves begun last and the time now.
public struct MoveClock: Sendable {
    struct Move: Sendable {
        var seq: Int
        var start: Double
        var length: Double
        /// The move's curve over its time; nil is linear (the doors: `DoorsStage` shapes them).
        var curve: UnitCurve?
        /// Ended early by `MoveDriver.finish`: at its end place, whatever the time.
        var done = false
        /// CLA-375: waits for SwiftUI's first animated frame (`start(seq:at:part:)`): at its
        /// start place until then. `start` holds the begin time meanwhile.
        var pending = false
        /// CLA-375 part 2: the move's way (`AppState.navForward`).
        var forward = true
        /// #1459: the doors between the main menu and Cover Flow, not a push.
        var doors = false
        /// It moves the whole screen, not the list alone.
        var whole = false
        /// A push or a pop: not the doors, nor the cover that turns or flies.
        var slides = true
        /// 1 to the left (forward), -1 to the right.
        var way: Double { forward ? 1 : -1 }
    }

    /// The moves begun last, oldest first (a few: a move ends in at most half a second).
    private(set) var moves: [Move] = []
    /// The time now, set on each display link tick and at a move's end.
    public internal(set) var now: Double = 0
    /// The display link's frame time at its last tick; 0 before one (root fix of the 60 Hz fault).
    public internal(set) var period: Double = 0
    static let keep = 8

    /// CLA-375 (log only): the seqs of the moves it holds.
    var seqs: [Int] { moves.map(\.seq) }

    mutating func begin(seq: Int, length: Double, curve: UnitCurve?, at: Double, pending: Bool = false,
                        forward: Bool = true, doors: Bool = false, whole: Bool = false, slides: Bool = true) {
        moves.removeAll { $0.seq == seq }
        moves.append(Move(seq: seq, start: at, length: max(length, 0.001), curve: curve, pending: pending,
                          forward: forward, doors: doors, whole: whole, slides: slides))
        if moves.count > Self.keep { moves.removeFirst(moves.count - Self.keep) }
        now = max(now, at)
    }

    /// CLA-375, build 153: the pending move `seq` starts at `at - used x length`, with `used` the
    /// smaller of the probe's `part` and its time since its begin over its length, both clamped to
    /// 0...1 (the curve is monotonic, so the smaller part is the smaller place). The seconds it
    /// waited, and its places (the curve at each part) for the log; nil when no such move is pending.
    mutating func start(seq: Int, at: Double, part: Double = 0)
        -> (waited: Double, fromValue: Double, fromTime: Double, used: Double)? {
        guard let i = moves.firstIndex(where: { $0.seq == seq && $0.pending }) else { return nil }
        let begun = moves[i].start, length = moves[i].length, curve = moves[i].curve
        let time = min(max((at - begun) / length, 0), 1)
        let value = min(max(part, 0), 1)
        let used = min(value, time)
        moves[i].start = at - used * length
        moves[i].pending = false
        func place(_ x: Double) -> Double { curve?.value(at: x) ?? x }
        return (at - begun, place(value), place(time), place(used))
    }

    /// CLA-375: pending moves begun `after` seconds or more before `time` start at `time`.
    /// True when one started.
    mutating func startStalled(at time: Double, after: Double) -> Bool {
        var any = false
        for i in moves.indices where moves[i].pending && time - moves[i].start >= after {
            moves[i].start = time
            moves[i].pending = false
            any = true
        }
        return any
    }

    /// Every move begun so far is at its end, without moving the time.
    mutating func finish() {
        for i in moves.indices { moves[i].done = true }
    }

    /// How far the screen that comes in with move `seq` is on its way, 0...1: the move's curve
    /// at the part of its time gone.
    /// 0 while that move has not begun yet (the first frame can come before the phone's begin);
    /// 1 once a newer move has begun and this one is no longer kept.
    public func progress(entering seq: Int) -> Double {
        if let move = moves.first(where: { $0.seq == seq }) { return progress(of: move) }
        return moves.contains { $0.seq > seq } ? 1 : 0
    }

    /// How far a screen that leaves, and was last shown at `seq`, is on its way, 0...1: by the
    /// first move begun after it. 0 while no such move has begun.
    public func progress(leaving seq: Int) -> Double {
        guard let move = move(leaving: seq) else { return 0 }
        return progress(of: move)
    }

    /// The first move begun after `seq`: the one a screen last shown at `seq` leaves with.
    private func move(leaving seq: Int) -> Move? { moves.filter { $0.seq > seq }.min { $0.seq < $1.seq } }

    /// CLA-375 part 2: the way of move `seq`; nil when it is not kept.
    func forward(of seq: Int) -> Bool? { moves.first { $0.seq == seq }?.forward }

    /// #1459: whether a side's own move is the doors: the move `came` for a screen that comes in,
    /// the first move after `seq` for one that leaves. Nil when that move is not kept.
    func doors(entering: Bool, seq: Int, came: Int) -> Bool? {
        (entering ? moves.first { $0.seq == came } : move(leaving: seq))?.doors
    }

    /// #1459: whether a screen last shown at `seq` leaves with the doors that open: the main menu
    /// under Cover Flow.
    func opensDoors(leaving seq: Int) -> Bool { move(leaving: seq).map { $0.doors && $0.forward } ?? false }

    // MARK: One strip
    // The screens of one layer lie side by side, as one strip, and each slide moves the whole strip.
    // So a press during a slide never puts two screens at one place. There are two layers: the whole
    // screens, and the lists inside one whole screen.

    /// The slides of `layer` begun before `seq`: for the lists, only those since the last whole move.
    private func before(_ seq: Int, _ layer: ClockedKind) -> [Move] {
        let older = moves.filter { $0.seq < seq }
        switch layer {
        case .screen: return older.filter { $0.whole && $0.slides }
        case .push: return older.reversed().prefix { !$0.whole }.filter(\.slides)
        }
    }

    /// The moves of `layer` begun after `seq`, oldest first: for the lists, only those before the next
    /// whole move (it takes the whole screen away, with its lists as they are).
    private func after(_ seq: Int, _ layer: ClockedKind) -> [Move] {
        let newer = moves.filter { $0.seq > seq }
        switch layer {
        case .screen: return newer.filter(\.whole)
        case .push: return Array(newer.prefix { !$0.whole })
        }
    }

    /// What is left of the slides before the move `came`, in screen widths (+ is to the right): the
    /// new screen comes in beside the one that was still coming in.
    func rest(before came: Int, _ layer: ClockedKind) -> Double {
        before(came, layer).reduce(0) { $0 + $1.way * (1 - progress(of: $1)) }
    }

    /// How far the slides after its own leaving move carry a screen last shown at `seq`.
    func carried(after seq: Int, _ layer: ClockedKind) -> Double {
        after(seq, layer).dropFirst().filter(\.slides).reduce(0) { $0 - $1.way * progress(of: $1) }
    }

    /// The first move of `layer` after `seq`: the one its screen leaves with.
    func leaves(_ seq: Int, _ layer: ClockedKind) -> (forward: Bool, doors: Bool, progress: Double)? {
        after(seq, layer).first.map { ($0.forward, $0.doors, progress(of: $0)) }
    }

    /// Whether a newer screen has the place of the one last shown at `seq` (a list, then MENU: the
    /// menu that comes back lies where the old one is). Then the old one is not drawn.
    func replaced(_ seq: Int, _ layer: ClockedKind) -> Bool {
        let moves = after(seq, layer)
        guard moves.first?.slides == true else { return false }
        var place = 0.0
        return moves.filter(\.slides).contains { place += $0.way; return place == 0 }
    }

    private func progress(of move: Move) -> Double {
        if move.done { return 1 }
        if move.pending { return 0 }  // CLA-375: SwiftUI has not drawn its first frame yet
        let part = min(max((now - move.start) / move.length, 0), 1)
        guard let curve = move.curve else { return part }
        return part >= 1 ? 1 : curve.value(at: part)
    }
}

/// Move-120 plan 3 (probe on #1053): reads the driver and puts its value in the environment for
/// everything under it. Only this modifier runs again on a tick; the transitions under it read
/// the environment, not the driver (run 50434503109: transitions that read the driver did not move).
struct MoveClockEnvironment: ViewModifier {
    let driver: MoveDriver?

    func body(content: Content) -> some View {
        content.environment(\.moveClock, driver?.clock)
    }
}

extension EnvironmentValues {
    /// Move-120 plan 3: the iPhone's move clock. Nil on the Mac, in previews and tests, and with
    /// `Features.clockMoves` off: then moves animate as before.
    @Entry public var moveDriver: MoveDriver? = nil
    /// Move-120 plan 3: the move clock's value now (`MoveClockEnvironment`); nil without a driver.
    @Entry var moveClock: MoveClock? = nil
    /// CLA-394 (tests only): Reduce Motion for the skins' views in place of the system's.
    /// Nil (the app, always): the system's value.
    @Entry var reduceMotionOverride: Bool? = nil
}

/// The system's Reduce Motion, unless a test sets `reduceMotionOverride`. The CI Mac has Reduce Motion
/// on, and SwiftUI's own value is read-only, so a view that reads that value alone draws its still
/// version in every window test there. The skins' views read this one (`MotionSeamTests` checks it).
@propertyWrapper struct ReduceMotion: DynamicProperty {
    @Environment(\.accessibilityReduceMotion) private var system
    @Environment(\.reduceMotionOverride) private var given

    init() {}

    var wrappedValue: Bool { PocketScreen.reduceMotion(system: system, override: given) }
}

/// Move-120 plan 3: how a screen move is drawn. `.today` (no driver: the Mac, previews, tests, the
/// iPhone app without its clock) is exactly the transitions as before the clock.
enum MoveWay: Equatable {
    case none  // Reduce Motion: no move
    case today
    case clocked

    static func of(reduceMotion: Bool, driver: Bool) -> MoveWay {
        reduceMotion ? .none : driver ? .clocked : .today
    }
}

/// Move-120 plan 3: which modifier a clocked move drives, with its own drawing as today.
enum ClockedKind: Equatable {
    case push
    case screen
}

/// Move-120 plan 3: one side of a clocked screen move. The SwiftUI transition still puts it in
/// and takes it away, and its animation (the same as today) still keeps a leaving screen until
/// the move ends; but `moving` is only "in the move or not" (1 in motion, 0 at rest), and the
/// place comes from the driver: `side` = `from` + (`to` - `from`) x the move's progress (its
/// curve at the part of its time gone). `Push` and `ClockedScreenMove` then draw that side as today.
struct ClockedSide: ViewModifier, Animatable {
    var moving: Double
    let kind: ClockedKind
    /// `AppState.navSeq` when the transition was made: for a screen that comes in, its own move;
    /// for one that leaves, the last move that showed it.
    let seq: Int
    /// CLA-375 part 2: the move this screen came in with. SwiftUI reads a screen's transition
    /// again at each update while it stays, so `seq` becomes the newest move; `came` does not.
    let came: Int
    let entering: Bool
    let from: Double
    let to: Double
    @Environment(\.moveClock) private var clock
    @Environment(\.navForward) private var forward
    @Environment(\.navDoors) private var navDoors
    @Environment(\.moveTrace) private var trace  // CLA-375: log only

    nonisolated var animatableData: Double {
        get { moving }
        set { moving = newValue }
    }

    /// The side at `progress` of the move.
    static func side(progress: Double, from: Double, to: Double) -> Double {
        from + (to - from) * progress
    }

    /// The side to draw now, and the way it is drawn in.
    /// CLA-375 part 2 (build 150): a screen coming in takes the place of the move it came with
    /// (`came`), in that move's way. A leaving screen has both sides, one inside the other: its
    /// `entering` side still draws what is left of its coming in, and this one adds the way out. So
    /// neither counts the other's part, and both keep the way of their own move.
    /// One strip: a slide moves all screens of its layer (`MoveClock.rest`, `carried`). For a single
    /// move it is the place as before. The doors, and the copy that opens them, move alone.
    static func place(clock: MoveClock?, moving: Double, entering: Bool, seq: Int, came: Int,
                      from: Double, to: Double, forward: Bool, kind: ClockedKind = .push,
                      doors: Bool = false) -> (side: Double, forward: Bool) {
        // At rest: in place before it leaves, home once it came. But a screen whose own slide already runs
        // moves with it, also while SwiftUI has not begun its animation yet (CLA-439: for one frame the
        // new screen lay over it).
        if moving <= 0 {
            guard !entering, let leaves = clock?.leaves(seq, kind), !leaves.doors, leaves.progress < 1 else {
                return (entering ? to : from, forward)
            }
        }
        guard let clock else { return (to, forward) }
        if entering {
            let way = clock.forward(of: came) ?? forward
            let own = side(progress: clock.progress(entering: came), from: from, to: to)
            guard !doors, from == 1, to == 0 else { return (own, way) }
            let rest = clock.rest(before: came, kind)
            return (own + (way ? rest : -rest), way)
        }
        guard let leaves = clock.leaves(seq, kind) else { return (from, forward) }
        let own = side(progress: leaves.progress, from: from, to: to)
        guard !leaves.doors else { return (own, leaves.forward) }
        let carried = clock.carried(after: seq, kind)
        return (own + (leaves.forward ? carried : -carried), leaves.forward)
    }

    private var place: (side: Double, forward: Bool) {
        Self.place(clock: clock, moving: moving, entering: entering, seq: seq, came: came, from: from, to: to,
                   forward: forward, kind: kind, doors: doors)
    }

    /// #1459: a side is drawn as its own move's kind until that move ends. A press during the doors
    /// starts another kind of move (the cover turns over): the doors were then drawn as a push, so
    /// the menu slid left over the screen and Cover Flow came in from the right.
    private var doors: Bool { clock?.doors(entering: entering, seq: seq, came: came) ?? navDoors }

    func body(content: Content) -> some View {
        let place = place
        let _ = report(place.side)  // CLA-375: log only
        // #1459: under Cover Flow, the old main menu is not drawn: its copy opens the doors
        // (`PocketScreen.doorsMenu`). At side -1 its halves are out of the screen.
        let under = !entering && clock?.opensDoors(leaving: seq) == true
        let hidden = !entering && moving > 0 && clock?.replaced(seq, kind) == true
        switch kind {
        case .push:
            content.opacity(hidden ? 0 : 1).animation(nil, value: hidden)
                .modifier(PushOffset(part: Push.offset(side: place.side, forward: place.forward)))
                .environment(\.navForward, place.forward)
        case .screen:
            content.opacity(hidden ? 0 : 1).animation(nil, value: hidden)
                .modifier(Self.screenMove(side: under ? -1 : place.side))
                .environment(\.navForward, under || place.forward)
                .environment(\.navDoors, doors)
                .environment(\.moveTraceName, trace == nil ? "" : "screen \(entering ? "in" : "out") \(entering ? came : seq)")  // CLA-393: log only
        }
    }

    /// CLA-393: what a clocked whole-screen move draws its side with (not `Animatable`).
    static func screenMove(side: Double) -> ClockedScreenMove { ClockedScreenMove(side: side) }

    /// CLA-375 (log only): what this side computed now, to the phone's move trace.
    private func report(_ side: Double) {
        guard let trace else { return }
        let progress = moving <= 0 ? nil : clock.map { entering ? $0.progress(entering: came) : $0.progress(leaving: seq) }
        trace.side(MoveSideSample(push: kind == .push, seq: entering ? came : seq, entering: entering, moving: moving, progress: progress,
                                  side: side, clockNow: clock?.now, clockSeqs: clock?.seqs ?? []))
    }

    /// The clocked transition for one kind of move: the screen that comes in goes from side 1
    /// to 0, the one that leaves from 0 to -1 (as `PocketScreen.slide` and `whole`).
    /// CLA-375 part 2: `came` is the move the screen came in with (nil: `seq`).
    static func transition(_ kind: ClockedKind, seq: Int, came: Int? = nil) -> AnyTransition {
        let came = came ?? seq
        return AnyTransition(AsymmetricTransition(
            insertion: ClockedTransition(kind: kind, seq: seq, came: came, entering: true, from: 1, to: 0),
            removal: ClockedTransition(kind: kind, seq: seq, came: came, entering: false, from: 0, to: -1)))
    }

    /// The clocked insertion of a screen that goes from side `from` to `to` (the doors' copy of
    /// the main menu opens from 0 to -1: `PocketScreen.doorsOpen`).
    static func entering(_ kind: ClockedKind, seq: Int, came: Int? = nil, from: Double, to: Double) -> AnyTransition {
        AnyTransition(ClockedTransition(kind: kind, seq: seq, came: came ?? seq, entering: true, from: from, to: to))
    }
}

/// CLA-394: one side of a clocked move as a SwiftUI `Transition` that says it has no motion.
/// SwiftUI swaps a transition with motion for a fade while the system's Reduce Motion is on
/// (proven on the CI Mac: no `ClockedSide` body ran, the screens stayed at their rest places).
/// On Jason's iPad that swap went on after Reduce Motion was turned off, until a restart. Our own
/// Reduce Motion path is unchanged: with our value on, the moves use `.identity` (`MoveWay.none`).
/// The same as `.modifier(active:identity:)`: `moving` is 1 off screen and 0 in place, and SwiftUI
/// animates `ClockedSide.moving` between them.
struct ClockedTransition: Transition {
    static var properties: TransitionProperties { TransitionProperties(hasMotion: false) }

    let kind: ClockedKind
    let seq: Int
    let came: Int
    let entering: Bool
    let from: Double
    let to: Double

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.modifier(ClockedSide(moving: phase.isIdentity ? 0 : 1, kind: kind, seq: seq, came: came, entering: entering,
                                     from: from, to: to))
    }
}
