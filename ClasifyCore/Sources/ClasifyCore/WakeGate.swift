/// CLA-226, CLA-316; CLA-461 (Jason "build" 22:11 JST 12-31): in the dark only the hold switch is
/// alive. A touch that began on the dark screen does nothing: no press, no turn, no tap, also when
/// the switch lights the screen in the meantime. The switch's own actions always pass. The phone
/// shell (`PhoneModel`) asks the gate for each input. Times are seconds on any clock that only goes forward.
public struct WakeGate: Sendable, Equatable {
    /// With no new touch, the gate opens this long after the dark touch lifted, so an
    /// input that comes with no touch (VoiceOver) is never held for long.
    public static let fallback = 1.0

    /// The touch that began in the dark is down, or lifted less than `fallback` ago.
    private var shut = false
    private var liftedAt: Double?

    public init() {}

    /// A finger came down, the first of a touch.
    public mutating func touchBegan(dark: Bool) {
        shut = dark
        liftedAt = nil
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
        shut = false
        liftedAt = nil
    }

    /// The touch that began in the dark still holds its inputs at `now`.
    public func holds(at now: Double) -> Bool {
        guard shut else { return false }
        guard let liftedAt else { return true }
        return now < liftedAt + Self.fallback
    }

    /// `action` does nothing at `now`: anything of a touch that began in the dark, and a press, a turn
    /// or a tap (`Action.isUserInput`) in the dark with no touch seen first. Not the switch's, and not the
    /// window's shape, which iOS can change while the switch's finger is still down.
    public func drops(_ action: Action, dark: Bool, at now: Double) -> Bool {
        switch action {
        case .wake, .setHold, .holdTap, .holdSlide, .screenShape: return false
        default: return holds(at: now) || (dark && action.isUserInput)
        }
    }
}
