import Foundation

/// CLA-278 (Jason 01:34 JST 12-14, a pilot): MENU held on the wheel goes to the main menu while
/// the finger is still down. Gesture recognition only, as `ClickWheel.press` is: the reducer
/// decides what `.holdHome` does. One value per touch: `down`, then `move` for each drag event,
/// `due` when the timer ends, and `lift` at the end.
struct HomeHold: Equatable {
    /// When the finger came down on MENU, while the hold can still fire.
    private(set) var downAt: Double?
    /// The hold fired in this touch, so its lift sends nothing.
    private(set) var fired = false

    /// The timer may end a little early; this much early still counts.
    static let grace = 0.01

    /// A new touch on `zone` at `time` (seconds). Only MENU starts a hold.
    mutating func down(on zone: ClickWheel.Zone?, at time: Double) {
        self = HomeHold()
        if zone == .menu { downAt = time }
    }

    /// A drag event: the finger is on `zone` and turned `moved` degrees in all. Off MENU, or a
    /// turn of more than `ClickWheel.clickSlop` (a press that became a turn), ends the hold.
    mutating func move(to zone: ClickWheel.Zone?, moved: Double) {
        if zone != .menu || moved > ClickWheel.clickSlop { downAt = nil }
    }

    /// The finger lifted (UIKit's lift on the iPhone) before the drag ended: no hold can fire now.
    mutating func release() { downAt = nil }

    /// Whether the hold fires at `time`: held `ClickWheel.holdHomeTime` and not fired yet. It
    /// fires once.
    mutating func due(at time: Double) -> Bool {
        guard let downAt, !fired, time - downAt >= ClickWheel.holdHomeTime - Self.grace else { return false }
        fired = true
        self.downAt = nil
        return true
    }

    /// The drag ended. True when the hold fired, so the lift sends no MENU.
    mutating func lift() -> Bool {
        let silent = fired
        self = HomeHold()
        return silent
    }
}
