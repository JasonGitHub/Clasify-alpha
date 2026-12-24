/// #1267 way B (CTO GO 19:20 JST 12-24): the open Duo always shows the album screen. iOS may
/// still give the inner display a tall window (Jason's Simulator log: "mask landscape (display
/// 669 pt)", then 669 x 951 after he turned it), because on a resizable scene the mask is only
/// a preference (TN3192). Then the app sends `.wide` all the same, and draws the same wide album
/// screen turned a quarter turn inside the tall window, so the picture stays fixed to the device.
/// Phones, iPads and the Duo's outer display are as before.
public enum InnerTurn: String, Equatable, Sendable {
    /// Drawn as it is: the window is wide, or this is not the inner display held wide only.
    case none
    /// The picture's top at the tall window's left edge, a quarter turn counterclockwise: the
    /// device was last held wide as iOS `landscapeLeft` (home side on the person's left, the
    /// device's left edge up), so the picture stays where it was on the device.
    case left
    /// The picture's top at the window's right edge, a quarter turn clockwise: the last wide way
    /// was iOS `landscapeRight` (the device's right edge up), or no wide way is known yet.
    case right

    /// The turn for a window `width` x `height` points on a display whose short side is `side`,
    /// when the app may turn `turns` and the last wide way was `lastWide` (`.left`, `.right`, or
    /// `.none` when the app has not been wide yet).
    /// #1267 (Builder 5's Duo run 51601365513): `upsideDown` is the tall window's own way: iOS can
    /// show it `portraitUpsideDown`, 180 degrees from `portrait`, and then the turn is the other one.
    public static func of(width: Double, height: Double, displayShortSide side: Double,
                          turns: PhoneTurns, lastWide: InnerTurn, upsideDown: Bool = false) -> InnerTurn {
        guard turns == .wideOnly, height > width, width > 0,
              side >= PhoneScreen.innerMinSide, side < PhoneScreen.iPadMinSide else { return .none }
        let portraitTurn: InnerTurn = lastWide == .left ? .left : .right
        return upsideDown ? (portraitTurn == .left ? .right : .left) : portraitTurn
    }

    /// The turn in degrees, clockwise as SwiftUI's `rotationEffect` turns.
    public var degrees: Double {
        switch self {
        case .none: return 0
        case .left: return -90
        case .right: return 90
        }
    }

    /// The size the album screen is laid out at in a window `width` x `height`: the window's own
    /// size, or the two sides swapped when turned (669 x 951 lays out as 951 x 669).
    public func contentSize(width: Double, height: Double) -> (width: Double, height: Double) {
        self == .none ? (width, height) : (height, width)
    }

    /// Where a point of the window (`x`, `y`, from its top left) lands on the album screen drawn
    /// turned in it (from the screen's own top left), so a finger acts on what it touches.
    public func contentPoint(x: Double, y: Double, width: Double, height: Double) -> (x: Double, y: Double) {
        switch self {
        case .none: return (x, y)
        case .right: return (y, width - x)  // the screen's top is at the window's right edge
        case .left: return (height - y, x)  // the screen's top is at the window's left edge
        }
    }

    /// A finger's move or speed in the window (`dx`, `dy`) as a move on the album screen.
    public func contentVector(dx: Double, dy: Double) -> (dx: Double, dy: Double) {
        switch self {
        case .none: return (dx, dy)
        case .right: return (dy, -dx)
        case .left: return (-dy, dx)
        }
    }

    /// The window's insets (top, left, bottom, right) as the album screen's own sides when turned.
    /// The album screen ignores the safe area (`PocketSkin`), as it does held wide; this keeps the
    /// sides right for any part that reads them.
    public func contentInsets(top: Double, left: Double, bottom: Double, right: Double)
        -> (top: Double, left: Double, bottom: Double, right: Double) {
        switch self {
        case .none: return (top, left, bottom, right)
        case .right: return (right, top, left, bottom)
        case .left: return (left, bottom, right, top)
        }
    }

    /// The play log line (fixed words and sizes only).
    public func line(width: Double, height: Double) -> String {
        "inner turned: \(rawValue), window \(Int(width.rounded())) x \(Int(height.rounded()))"
    }
}

extension PhoneScreen {
    /// #1267 way B: `shape` as the app sends it, when the app may turn `turns`. A tall window on
    /// the Duo's inner display that turns wide only is sent as `.wide`: the album screen stays and
    /// is drawn turned (`InnerTurn`). Anything else is `sent(_:displayShortSide:)`.
    public static func sent(_ shape: PhoneScreen, displayShortSide side: Double, turns: PhoneTurns,
                            innerScreenShown: Bool = innerScreenShown) -> PhoneScreen {
        if innerScreenShown, turns == .wideOnly, shape == .tall, side >= innerMinSide, side < iPadMinSide { return .wide }
        return sent(shape, displayShortSide: side, innerScreenShown: innerScreenShown)
    }
}

/// #1267 way B (Jason's Simulator run 18:27 JST 12-24): the turn kept from window size to window
/// size. The last wide way comes from each wide window; the same size twice changes nothing.
public struct InnerTurnTracker: Equatable, Sendable {
    /// How the album screen is drawn now.
    public private(set) var turn: InnerTurn = .none
    /// The last wide way (`.left` for iOS `landscapeLeft`, `.right` for `landscapeRight`), `.none`
    /// before the first wide window.
    public private(set) var lastWide: InnerTurn = .none
    /// The last size and rule seen, so a repeat is skipped.
    private var last: Seen?

    private struct Seen: Equatable, Sendable {
        var width, height, side: Double
        var turns: PhoneTurns
        var upsideDown: Bool
    }

    public init() {}

    /// A window `width` x `height` on a display whose short side is `side`, with the rule `turns`
    /// and, for a wide window, the way iOS shows it (`wideWay`: `.left`, `.right`, or `.none` when
    /// not known). Returns the log line when the turn changes, else nil.
    public mutating func update(width: Double, height: Double, displayShortSide side: Double,
                                turns: PhoneTurns, wideWay: InnerTurn, upsideDown: Bool = false) -> String? {
        // Codex on #1329: a turn from one wide way straight to the other keeps the size, so the
        // way is kept before the repeat check.
        if width > height, wideWay != .none { lastWide = wideWay }
        let seen = Seen(width: width, height: height, side: side, turns: turns, upsideDown: upsideDown)
        guard seen != last else { return nil }
        last = seen
        let new = InnerTurn.of(width: width, height: height, displayShortSide: side, turns: turns, lastWide: lastWide,
                               upsideDown: upsideDown)
        guard new != turn else { return nil }
        turn = new
        // #1267 (CTO): a first unfold held tall has no wide way yet and takes `.right`; the line
        // says so, so a Simulator run shows whether that is 180 degrees off.
        guard new != .none else { return new.line(width: width, height: height) }
        return new.line(width: width, height: height) + (upsideDown ? ", tall upside down" : ", tall portrait")
            + (lastWide == .none ? ", no wide way seen yet" : "")
    }
}

/// #1267 way B (Builder 5's Duo run 51587941163): the window's size for the shape and the turn
/// comes from the scene (its window's bounds), never from a SwiftUI layout read, which the turned
/// frame can change (669 x 951 and 951 x 951 in turn, 4,784 lines).
public enum WindowSize {
    /// The size to use: the scene's window size when it is known and not empty, else the layout
    /// read (only before the window has a scene).
    public static func pick(scene: (width: Double, height: Double)?,
                            layout: (width: Double, height: Double)) -> (width: Double, height: Double) {
        guard let scene, scene.width > 0, scene.height > 0 else { return layout }
        return scene
    }
}
