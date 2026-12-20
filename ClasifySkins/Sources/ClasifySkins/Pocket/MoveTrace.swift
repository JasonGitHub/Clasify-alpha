import SwiftUI

/// CLA-375 (log only, proof first): the left list box grows wider at the end of a Back move,
/// then slides back. The phone traces each push and pop: where the pane's right edge and each
/// screen are drawn at each display tick, and what each clocked side computes when SwiftUI asks
/// for its body. Nil on the Mac and in the tests: then nothing is added and nothing is called.
public struct MoveTraceSink: Sendable {
    /// A push or a pop began: its name ("push", "pop"), `AppState.navSeq`, its length in
    /// seconds, and whether it takes its place from the move clock.
    public var began: @MainActor @Sendable (_ name: String, _ seq: Int, _ length: Double, _ clocked: Bool) -> Void
    /// A clocked side's body ran (`ClockedSide`).
    public var side: @MainActor @Sendable (MoveSideSample) -> Void
    /// CLA-393 (log only): `ScreenMove`'s body ran with `side`, the value it draws (SwiftUI
    /// animates it: `ScreenMove` is `Animatable`). `name` is its clocked side's, as "screen out 8".
    public var drawn: (@MainActor @Sendable (_ name: String, _ side: Double) -> Void)?

    public init(began: @escaping @MainActor @Sendable (_ name: String, _ seq: Int, _ length: Double, _ clocked: Bool) -> Void,
                side: @escaping @MainActor @Sendable (MoveSideSample) -> Void,
                drawn: (@MainActor @Sendable (_ name: String, _ side: Double) -> Void)? = nil) {
        self.began = began
        self.side = side
        self.drawn = drawn
    }
}

/// CLA-375 (log only): what one clocked side computed in one body.
public struct MoveSideSample: Sendable, Equatable {
    /// A push or pop (true), or a whole-screen move.
    public var push: Bool
    /// The transition's `navSeq`.
    public var seq: Int
    public var entering: Bool
    /// SwiftUI's animated part: 1 in motion, 0 at rest.
    public var moving: Double
    /// The move's progress from the clock; nil at rest or with no clock in the environment.
    public var progress: Double?
    /// The side drawn: 0 home, 1 or -1 off.
    public var side: Double
    /// The clock's time and the moves it holds, as the side read them (a stale environment
    /// shows here as an old time or a missing move).
    public var clockNow: Double?
    public var clockSeqs: [Int]
}

extension EnvironmentValues {
    /// CLA-375 (log only): the phone's move trace. Nil on the Mac and in the tests.
    @Entry public var moveTrace: MoveTraceSink? = nil
    /// CLA-393 (log only): the name of the clocked side around a `ScreenMove` ("screen out 8"),
    /// so its drawn side goes to the trace under that name. "" with no trace.
    @Entry var moveTraceName: String = ""
    /// CLA-375 (log only): a 1 x 1 marker at the top right of the list box (the pane), so the
    /// phone can read where its right edge is drawn. Nil on the Mac and in the tests.
    @Entry public var paneEdgeMarker: (@MainActor @Sendable () -> AnyView)? = nil
}
