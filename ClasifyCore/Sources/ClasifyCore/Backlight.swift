/// CLA-226 (Jason 21:31 JST 12-14): the iPhone only; CLA-455: hold does it now, in place of the
/// Stay On setting. With hold on, the myPod screen goes dark after `darkAfter` seconds with no touch, while the phone stays awake
/// (`keepAwake(at:)`) and the app is in front. CLA-461: only a touch on the hold switch lights it (`.wake`).
extension AppState {
    /// Seconds with no touch before the screen goes dark.
    public static let darkAfter = 20.0

    /// The screen may go dark now: the phone stays awake and the app is in front.
    func mayBeDark(at now: Double) -> Bool { appFront && keepAwake(at: now) }

    /// A dark screen may stay dark: hold is on and the app is in front. CLA-317 (Jason
    /// 01:26 JST 12-15, "stay dark and give it back to ios to lock"): also after the music has
    /// been stopped `keepAwakeAfterStop` seconds; then auto-lock is on again and the phone
    /// locks from dark.
    func mayStayDark() -> Bool { features.holdSwitch && hold && appFront }

    /// The screen goes dark now: lit, `darkAfter` seconds after the last touch.
    public func darkDue(at now: Double) -> Bool { !backlightDark && mayBeDark(at: now) && now >= lastTouchAt + Self.darkAfter }

    /// The dark screen lights now, with no touch: hold went off, or the app left the
    /// front. Not after 2 minutes stopped (CLA-317): it stays dark while the phone may lock.
    public func litDue(at now: Double) -> Bool { backlightDark && !mayStayDark() }
}
