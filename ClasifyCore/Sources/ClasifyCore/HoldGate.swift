extension Action {
    /// CLA-455: hold refuses this action in the reducer: a press, a turn or a tap. Not the switch
    /// itself, and not `.transport`, which the lock card sends (it works as today).
    var holdRefuses: Bool {
        switch self {
        case .setHold, .transport: false
        case .lockedTouch: true
        default: isUserInput
        }
    }
}

extension AppState {
    /// CLA-461: with hold on, `action` makes no click and no tap. A press on the wheel or the center
    /// on the lit screen sounds and feels as with hold off, and does nothing. The album screen has no
    /// wheel: a press there comes from the screen.
    public func holdMutes(_ action: Action) -> Bool {
        guard hold else { return false }
        switch action {
        case .select, .menu, .play, .next, .prev: return backlightDark || innerShows
        default: return true
        }
    }
}

/// CLA-455: hold on the iPhone. A touch on a locked control does nothing and counts once, also
/// when it is a long turn, a hold, or a press that SwiftUI sends after the lift. The phone shell
/// (`PhoneModel`) asks the gate for each input of the skin.
public struct HoldGate: Sendable, Equatable {
    /// What happens to an input.
    public enum Verdict: Sendable, Equatable {
        /// It acts as usual.
        case pass
        /// The first locked input of its touch: it only counts (`.lockedTouch`).
        case count
        /// Another one of the same touch: dropped.
        case drop
    }

    private var counted = false

    public init() {}

    /// A finger came down, the first of a touch.
    public mutating func touchBegan() { counted = false }

    /// What happens to `action` from the skin. The album screen's own keys send `.transport`:
    /// these are touches too, so hold refuses them here.
    public mutating func verdict(_ action: Action, hold: Bool) -> Verdict {
        guard hold, action.holdRefuses || action.isTransport else { return .pass }
        return locked()
    }

    /// A touch came down on the wheel or the center while hold is on: it counts at once, not at
    /// its lift.
    public mutating func locked() -> Verdict {
        defer { counted = true }
        return counted ? .drop : .count
    }
}

private extension Action {
    var isTransport: Bool { if case .transport = self { true } else { false } }
}
