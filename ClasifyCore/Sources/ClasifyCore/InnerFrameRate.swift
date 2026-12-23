/// #1241: until when the album screen (the Duo's inner display, a phone on its side) asks for the
/// fast frame rate, as the front Cover Flow does while it moves (CLA-364, `FrameRateRequest`):
/// - a finger drags the strip or swipes the song page: until `fingerLinger` after the state the
///   last finger move made (each move asks again, so a finger held still stops asking);
/// - the strip glides, or the album opens or closes: until the spring rests (`restTime`).
/// At rest nil: nothing is asked. The answer is always a time, never open, so no request can stay
/// on while the screen rests. Plain values, on the state's clock.
public enum InnerFrameRate {
    /// A finger's last move keeps the request this long (a few frames at 60 Hz).
    public static let fingerLinger = 0.2

    /// When `spring` comes to rest (`CoverFlowSpring.rests`), in its own seconds; at most 5 s on.
    public static func restTime(_ spring: CoverFlowSpring) -> Double {
        var t = spring.start
        while !spring.rests(at: t) && t < spring.start + 5 { t += 1.0 / 120 }
        return t
    }

    /// Until when the album screen asks, at `now`; nil: nothing. `reduceMotion`: the glide and the
    /// open draw no frames between their ends (spec 10), so only a finger asks.
    public static func until(_ state: AppState, at now: Double, reduceMotion: Bool) -> Double? {
        guard state.innerShows, state.innerLook == .albums else { return nil }
        let inner = state.inner
        var ends: [Double] = []
        if inner.drag != nil || inner.page != nil { ends.append(now + fingerLinger) }
        if !reduceMotion {
            ends += [inner.glide, inner.move].compactMap { $0.map(restTime) }
        }
        return ends.filter { $0 > now }.max()
    }
}
