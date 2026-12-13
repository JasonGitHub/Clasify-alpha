import Foundation

/// A held wheel key, the same for every key (Jason 08:12 JST 12-14: all button long presses are
/// consistent). MENU held `ClickWheel.keyHoldTime` goes to the main menu (CLA-278); the center
/// held on Now Playing adds the playing song to the library (#809). Gesture recognition only, as
/// `ClickWheel.press` is: the reducer decides what the action does. One value per touch: `down`,
/// then `move` for each drag event, `due` when the timer ends, and `lift` at the end.
struct KeyHold: Equatable {
    /// The key that holds in this touch, while the hold can still fire.
    private(set) var key: ClickWheel.Zone?
    /// When the finger came down on `key`.
    private(set) var downAt: Double?
    /// The hold fired in this touch, so its lift sends nothing.
    private(set) var fired = false

    /// The timer may end a little early; this much early still counts.
    static let grace = 0.01

    /// A new touch on `zone` at `time` (seconds). Only a key in `keys` starts a hold.
    mutating func down(on zone: ClickWheel.Zone?, at time: Double, keys: Set<ClickWheel.Zone>) {
        self = KeyHold()
        if let zone, keys.contains(zone) { key = zone; downAt = time }
    }

    /// A drag event: the finger is on `zone` and turned `moved` degrees in all. Off the key, or
    /// a turn of more than `ClickWheel.clickSlop` (a press that became a turn), ends the hold.
    mutating func move(to zone: ClickWheel.Zone?, moved: Double) {
        if zone != key || moved > ClickWheel.clickSlop { downAt = nil }
    }

    /// The finger lifted (UIKit's lift on the iPhone) before the drag ended: no hold can fire now.
    mutating func release() { downAt = nil }

    /// The key whose hold fires at `time`: held `ClickWheel.keyHoldTime` and not fired yet, or
    /// nil. It fires once.
    mutating func due(at time: Double) -> ClickWheel.Zone? {
        guard let downAt, !fired, time - downAt >= ClickWheel.keyHoldTime - Self.grace else { return nil }
        fired = true
        self.downAt = nil
        return key
    }

    /// The drag ended. True when the hold fired, so the lift sends no press.
    mutating func lift() -> Bool {
        let silent = fired
        self = KeyHold()
        return silent
    }
}
