import SwiftUI

/// One side of a whole-screen move, between a half screen and a full one. `side` is as in
/// `Push`: 1 is the incoming screen before it comes in, -1 the outgoing screen after it goes,
/// and 0 a screen in place. Most moves push, as `Push` does.
///
/// Between the main menu and Cover Flow (`AppState.navMove` is `.doors`), the menu opens like two doors
/// instead (Round 9, card AE, change 82): the left half (the title bar and the list) slides
/// left and fades out, and the right half (the covers) slides right. Cover Flow is behind
/// them, with no title bar and no names. The names fade in as the doors finish, then the title
/// bar slides down (CLA-73).
/// MENU does the reverse. The views read the stage from `doorsStage`. On the way in, a new copy
/// of the main menu opens the doors over Cover Flow (`PocketScreen.doorsMenu`), with this
/// modifier as its insertion: the removed main menu cannot (CLA-63).
///
/// The move runs on a linear animation (`DoorsStage.openTime` or `closeTime`), and this
/// modifier gives each frame its own curves. It reads the direction and the kind of move
/// from the environment, as `Push` does: a removed screen keeps the transition of its last update.
struct ScreenMove: ViewModifier, Animatable {
    var side: Double
    @Environment(\.navForward) private var forward
    @Environment(\.navDoors) private var doors

    // `Animatable` is nonisolated while `ViewModifier` is on the main actor. `side` is a plain
    // Double in a value type, so reading and writing it from any isolation is safe.
    nonisolated var animatableData: Double {
        get { side }
        set { side = newValue }
    }

    func body(content: Content) -> some View {
        Self.draw(content, side: side, forward: forward, doors: doors)
    }

    /// One side drawn: the push's offset, or the doors' stage for the views below.
    static func draw(_ content: some View, side: Double, forward: Bool, doors: Bool) -> some View {
        let part = doors ? 0 : Push.offset(side: side, forward: forward)
        return staged(content, side: side, forward: forward, doors: doors)
            .visualEffect { view, proxy in view.offset(x: part * proxy.size.width) }
    }

    /// The doors' stage for the views below.
    static func staged(_ content: some View, side: Double, forward: Bool, doors: Bool) -> some View {
        content.environment(\.doorsStage, doors ? DoorsStage(side: side, forward: forward) : DoorsStage())
    }
}

/// CLA-393: `ScreenMove` for a clocked move (`ClockedSide`), drawn the same way. It is not
/// `Animatable`, as `Push` is not: the clock gives every frame its side, so an animation that
/// reaches the screen (the set 158 walk: drawn 0.13 while the clock said 0.00) cannot move it.
struct ClockedScreenMove: ViewModifier {
    let side: Double
    @Environment(\.navForward) private var forward
    @Environment(\.navDoors) private var doors
    @Environment(\.moveTrace) private var trace  // CLA-393: log only
    @Environment(\.moveTraceName) private var traceName

    func body(content: Content) -> some View {
        let _ = report()  // CLA-393: log only
        ScreenMove.staged(content, side: side, forward: forward, doors: doors)
            .modifier(PushOffset(part: doors ? 0 : Push.offset(side: side, forward: forward)))  // CLA-439
    }

    /// CLA-393 (log only): the side this body draws, to the phone's move trace, under the name
    /// of its clocked side. Nothing with no trace or outside a clocked side.
    private func report() {
        guard let drawn = trace?.drawn, !traceName.isEmpty else { return }
        drawn(traceName, side)
    }
}

/// Where the doors and Cover Flow's title bar and names are at one moment of the move.
struct DoorsStage: Equatable {
    /// How far the main menu's doors are open: 0 closed, 1 fully open. The left half moves
    /// `open` x 150 points left and fades out; the right half moves the same distance right.
    var open = 0.0
    /// Cover Flow's title bar, in points from its place: -20 is above the screen.
    var headerY = 0.0
    /// The opacity of Cover Flow's album and artist names.
    var names = 1.0

    /// Opening: the doors take 0.25 s, speeding up. The names fade in from 0.2 s to 0.3 s
    /// (CLA-70). After the doors open, the title bar slides down from 0.25 s to 0.5 s,
    /// slowing down, as in the mockup (CLA-73).
    static let openTime = 0.5
    /// Closing: the names go at once and the title bar slides up in 0.1 s. Then the doors
    /// close in 0.25 s, slowing down.
    static let closeTime = 0.35

    /// The mockup's `cubic-bezier(0.55,0,1,0.45)` and `cubic-bezier(0,0.55,0.45,1)`.
    static var easeIn: UnitCurve { .bezier(startControlPoint: UnitPoint(x: 0.55, y: 0), endControlPoint: UnitPoint(x: 1, y: 0.45)) }
    static var easeOut: UnitCurve { .bezier(startControlPoint: UnitPoint(x: 0, y: 0.55), endControlPoint: UnitPoint(x: 0.45, y: 1)) }

    init() {}

    /// The stage of one screen in the move. A negative `side` is the screen that goes, a
    /// positive one the screen that comes. On the way in (`forward`) the main menu goes and
    /// Cover Flow comes; on the way back, the other way round.
    init(side: Double, forward: Bool) {
        func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
        let going = side < 0
        switch (forward, going) {
        case (true, true):  // the main menu opens
            let t = Self.openTime * abs(side)
            open = Self.easeIn.value(at: clamp(t / 0.25))
        case (true, false):  // Cover Flow, behind the doors
            let t = Self.openTime * (1 - side)
            headerY = -20 * (1 - Self.easeOut.value(at: clamp((t - 0.25) / 0.25)))
            names = clamp((t - 0.2) / 0.1)
        case (false, true):  // Cover Flow, before the doors close over it
            let t = Self.closeTime * abs(side)
            headerY = -20 * Self.easeIn.value(at: clamp(t / 0.1))
            names = t > 0 ? 0 : 1
        case (false, false):  // the main menu closes
            let t = Self.closeTime * (1 - side)
            open = 1 - Self.easeOut.value(at: clamp((t - 0.1) / 0.25))
        }
    }
}

private struct NavDoorsKey: EnvironmentKey {
    static let defaultValue = false
}

private struct DoorsStageKey: EnvironmentKey {
    static let defaultValue = DoorsStage()
}

extension EnvironmentValues {
    /// True when the last whole-screen move was between the main menu and Cover Flow.
    var navDoors: Bool {
        get { self[NavDoorsKey.self] }
        set { self[NavDoorsKey.self] = newValue }
    }

    /// The stage of the doors move for the views of one screen. In place, nothing moves.
    var doorsStage: DoorsStage {
        get { self[DoorsStageKey.self] }
        set { self[DoorsStageKey.self] = newValue }
    }
}

/// One half of the main menu in the doors move: the left half (`side` -1) slides left and
/// fades out, the right half (`side` 1) slides right.
/// #1459: `stage` is already the place for this frame, so SwiftUI must add no animation to it: a
/// second press during the doors gave them its own move, and they opened late. The transaction
/// must cover the content too: SwiftUI animates an offset where the content is drawn, so a
/// scoped `.animation(nil)` or `.transaction(_:body:)` does not stop it (run 52302767714).
struct DoorHalf: ViewModifier {
    /// Under this the doors are shut (0.15 pt), and the screen at rest keeps its own animations:
    /// the closing stage may end a rounding error above 0.
    static let shut = 0.001
    let side: Double
    @Environment(\.doorsStage) private var stage

    func body(content: Content) -> some View {
        content
            .offset(x: side * stage.open * Pocket.paneWidth)
            .opacity(side < 0 ? 1 - stage.open : 1)
            .transaction { [open = stage.open] in if open > Self.shut { $0.animation = nil } }
    }
}

/// Cover Flow's title bar in the doors move: above the screen until it slides down.
struct DoorsHeader: ViewModifier {
    @Environment(\.doorsStage) private var stage

    func body(content: Content) -> some View {
        content.offset(y: stage.headerY)
    }
}
