/// CLA-226, CLA-316: Keep Screen On on the iPhone. The touch that lights the dark screen does
/// nothing else: no press, no turn, no tap. The phone shell (`PhoneModel`) asks the gate for
/// each input. Times are seconds on any clock that only goes forward.
public struct WakeGate: Sendable, Equatable {
    /// With no new touch, the gate opens this long after the waking touch lifted, so an
    /// input that comes with no touch (VoiceOver) is never held for long.
    public static let fallback = 1.0

    /// What happens to an input.
    public enum Verdict: Sendable, Equatable {
        /// It belongs to the touch that lit the screen: dropped.
        case drop
        /// An input on the dark screen with no touch seen first: it only lights the screen.
        case wake
        /// It acts as usual.
        case pass
    }

    /// The touch that lit the screen is down, or lifted less than `fallback` ago.
    private var waking = false
    private var liftedAt: Double?

    public init() {}

    /// A finger came down, the first of a touch. True when this touch lights the dark screen.
    public mutating func touchBegan(dark: Bool) -> Bool {
        waking = dark
        liftedAt = nil
        return dark
    }

    /// The last finger of a touch lifted.
    public mutating func lifted(at now: Double) {
        // CLA-316: the gate stays shut after the lift. The wheel sends its press from SwiftUI's
        // drag end, which can come after UIKit's lift. It opens at the next touch, when the
        // app leaves, or `fallback` seconds after the lift.
        liftedAt = now
    }

    /// The app left the front: the gate opens.
    public mutating func left() {
        waking = false
        liftedAt = nil
    }

    /// The waking touch still holds its inputs at `now`.
    public func holds(at now: Double) -> Bool {
        guard waking else { return false }
        guard let liftedAt else { return true }
        return now < liftedAt + Self.fallback
    }

    /// What happens to an input at `now`. `userInput`: a press, a turn or a tap (`Action.isUserInput`).
    public func verdict(userInput: Bool, dark: Bool, at now: Double) -> Verdict {
        if holds(at: now) { return .drop }
        return dark && userInput ? .wake : .pass
    }
}
