/// CLA-462 (Jason's "go" 01:42 JST 1-1): one light tap (`HapticFeel.Event.icon`) when the iPhone app has
/// turned on its side, and one when it is upright again. This says whether a turn taps; the phone shell
/// (`PhoneTurnTap`) plays it when the turn ends. Times are seconds on any clock that only goes forward.
public struct SideTurnTap: Sendable, Equatable {
    /// A turn this soon after the app came to the front, or after the album screen was first
    /// allowed (a start), is the app finding the phone on its side already: no tap.
    public static let settle = 1.0

    private var front = false
    private var allowed = false
    /// When the app last came to the front or was last allowed to turn, the later one.
    private var since = 0.0
    /// The side the app was last turned to, as iOS names it; `.none` when upright or not known.
    private var way: InnerTurn = .none

    public init() {}

    /// The app is in front (`active`), or left it.
    public mutating func front(_ active: Bool, at now: Double) {
        if active && !front { since = now }
        front = active
    }

    /// The album screen may show (`AppState.sidewaysAllowed`), or not.
    public mutating func allowed(_ may: Bool, at now: Double) {
        if may && !allowed { since = now }
        allowed = may
    }

    /// Whether the change of the window's shape from `old` to the one of `state` at `now` taps.
    /// Phones only: a fold or an unfold of the Duo, and its two displays, never do.
    public func taps(from old: PhoneScreen, in state: AppState, display: DisplayKind, at now: Double) -> Bool {
        guard display == .phone, (old == .wide) != (state.phoneScreen == .wide) else { return false }
        guard state.phoneScreen != .wide || state.innerShows else { return false }
        return settled(state, at: now)
    }

    /// CLA-463: the app is turned to `new` now (`.left`, `.right`, or `.none` for upright). Whether that
    /// is a flip from one side to the other that taps: the window keeps its shape, so `taps` never sees it.
    public mutating func flips(to new: InnerTurn, in state: AppState, display: DisplayKind, at now: Double) -> Bool {
        let old = way
        way = new
        guard display == .phone, old != .none, new != .none, old != new, state.innerShows else { return false }
        return settled(state, at: now)
    }

    private func settled(_ state: AppState, at now: Double) -> Bool {
        front && allowed && !state.hold && now >= since + Self.settle
    }

    /// The turn has ended: the tap still comes only with the app in front.
    public var lands: Bool { front }
}
