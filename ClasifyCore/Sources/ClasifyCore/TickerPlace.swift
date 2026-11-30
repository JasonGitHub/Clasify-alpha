/// CLA-209: the place that the Spotify ticker reports each second between two cluster states:
/// the newest state's place plus the time since it, never past the song's length. At the end
/// the ticker stops (`last`) and waits for Spotify's next state: with no state, nothing more is
/// reported, so no listening time counts past the song. In the core, so the rule has tests.
public enum TickerPlace {
    /// `duration` 0 means the length is not known: the place goes on, as before.
    public static func next(position: Double, elapsed: Double, duration: Double) -> (place: Double, last: Bool) {
        let place = position + elapsed
        guard duration > 0 else { return (place, false) }
        return (min(place, duration), place >= duration)
    }
}
