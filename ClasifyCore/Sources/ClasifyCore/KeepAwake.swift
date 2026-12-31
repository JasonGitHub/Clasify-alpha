/// CLA-226 (Jason 21:31 JST 12-14), the iPhone only; CLA-455: hold does it now, in place of the
/// Stay On setting, with the same rules and numbers. With hold on, the phone does not lock by itself while myPod is open in front, until the music has been stopped
/// for `keepAwakeAfterStop` seconds. The phone shell sets the idle timer from `keepAwake(at:)`.
extension AppState {
    /// Seconds with no song playing before the phone may lock again.
    public static let keepAwakeAfterStop = 120.0

    /// The phone stays awake now: hold is on, the app is in front (not under Control
    /// Center, a call or the app switcher; Codex on #860), and a song plays or stopped less than
    /// `keepAwakeAfterStop` seconds ago.
    public func keepAwake(at now: Double) -> Bool {
        guard features.holdSwitch, hold, appFront else { return false }
        guard let stopped = playStoppedAt else { return true }
        return now < stopped + Self.keepAwakeAfterStop
    }
}
