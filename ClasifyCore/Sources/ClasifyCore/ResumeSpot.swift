/// CLA-331 (Jason 13:25 JST 12-15): the last song, its list and its place, kept across an app
/// close or update. Saved in the settings store as IDs and whole seconds only. A later change
/// shows it paused after a restart; the music never starts by itself.
public struct ResumeSpot: Equatable, Sendable {
    public var service: MusicService
    /// The list ID: a playlist, an album, `Playlist.likedSongsID` or an artist. "" is no list
    /// of ours (a song Spotify played from a station, `.adopted` with no list), as in `TrackRef`.
    public var list: String
    public var track: String
    /// The place in whole seconds.
    public var t: Double

    public init(service: MusicService, list: String, track: String, t: Double) {
        self.service = service; self.list = list; self.track = track
        self.t = max(0, t.rounded(.down))
    }

    /// While a song plays, its place is written at most once per `step` seconds, never on each tick.
    public static let step = 15.0

    enum Key {
        static let service = "resume.service"
        static let list = "resume.list"
        static let track = "resume.track"
        static let t = "resume.t"
        static let all = [service, list, track, t]
    }

    /// The saved spot, or nil when none is saved or a part is missing or unknown.
    public init?(from store: some SettingsStore) {
        guard let service = store.string(forKey: Key.service).flatMap(MusicService.init(rawValue:)),
              let list = store.string(forKey: Key.list),  // "" is a song with no list (Codex on #892)
              let track = store.string(forKey: Key.track), !track.isEmpty,
              let t = store.string(forKey: Key.t).flatMap(Double.init), t.isFinite
        else { return nil }
        self.init(service: service, list: list, track: track, t: t)
    }

    /// Writes `spot`, or removes every key when it is nil.
    public static func save(_ spot: ResumeSpot?, to store: some SettingsStore) {
        guard let spot else { return Key.all.forEach { store.set(nil, forKey: $0) } }
        store.set(spot.service.rawValue, forKey: Key.service)
        store.set(spot.list, forKey: Key.list)
        store.set(spot.track, forKey: Key.track)
        store.set(String(Int(spot.t)), forKey: Key.t)
    }

    /// The same song in the same list of the same service, at any place.
    func sameSong(_ other: ResumeSpot?) -> Bool {
        guard let other else { return false }
        return service == other.service && list == other.list && track == other.track
    }

    /// What to write after an action, or nil for no write. `before` and `after` are the spots
    /// of the state before and after it, `written` the last value written (or loaded), and
    /// `now` true for the moments a kill or an update can come next (a quit, the app leaving
    /// the front), which write the place as it is.
    /// - Another song, or none (a stop, a sign out, a service switch): written, or removed.
    /// - The same song: written when paused at another place (a pause, a scrub), or when the
    ///   place moved `step` seconds or more from the written one while it plays.
    /// Before the first song of a run both are nil, so a spot from the last run stays.
    public static func write(before: ResumeSpot?, after: ResumeSpot?, written: ResumeSpot?, playing: Bool,
                             now: Bool = false) -> Write? {
        guard let after else { return before == nil ? nil : .remove }
        guard after.sameSong(written) else { return .spot(after) }
        guard let written, after.t != written.t else { return nil }
        if now || !playing || abs(after.t - written.t) >= step { return .spot(after) }
        return nil
    }

    public enum Write: Equatable, Sendable {
        case spot(ResumeSpot), remove
    }
}

extension AppState {
    /// CLA-331: the spot of the song on screen, or nil when there is none.
    public var resumeSpot: ResumeSpot? {
        current.map { ResumeSpot(service: service, list: $0.playlist, track: $0.track, t: t) }
    }
}
