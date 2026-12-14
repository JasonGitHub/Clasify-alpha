/// CLA-226 (Jason 21:31 JST 12-14): Keep Screen On, the iPhone only. With the setting On, the
/// myPod screen goes dark after `darkAfter` seconds with no touch, while the phone stays awake
/// (`keepAwake(at:)`) and the app is in front. The first touch only lights it (`.wake`).
extension AppState {
    /// Seconds with no touch before the screen goes dark.
    public static let darkAfter = 20.0

    /// The screen may be dark now: the phone stays awake and the app is in front.
    func mayBeDark(at now: Double) -> Bool { appFront && keepAwake(at: now) }

    /// The screen goes dark now: lit, `darkAfter` seconds after the last touch.
    public func darkDue(at now: Double) -> Bool { !backlightDark && mayBeDark(at: now) && now >= lastTouchAt + Self.darkAfter }

    /// The dark screen lights now, with no touch: the setting went Off, the music has been stopped
    /// for 2 minutes (so the phone may lock as normal), or the app left the front.
    public func litDue(at now: Double) -> Bool { backlightDark && !mayBeDark(at: now) }
}
