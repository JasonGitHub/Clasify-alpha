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

    /// Spotify plays a song only in a list (its Connect play needs a context), so a Spotify song
    /// with no list of ours is not kept: Play could not load it (Codex on #900).
    public var canPlayBack: Bool { !(service == .spotify && list.isEmpty) }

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
        current.map { ResumeSpot(service: service, list: $0.playlist, track: $0.track, t: t) }.flatMap { $0.canPlayBack ? $0 : nil }
    }
}

/// CLA-331: the restore's part of AppState, on the heap (`Heap`), as Search's.
struct ResumeState: Equatable, Sendable {
    /// The spot from the last run, until its song is known (it then shows) or gone.
    var waiting: ResumeSpot?
    /// The restored song on screen, paused and not loaded: Play loads it at `AppState.t`.
    var pick: TrackRef?
    /// The read of the waiting spot's list (or song) runs.
    var reading = false
    /// That read failed: tried again when the network comes back or the app comes to the front.
    var failed = false
    /// Play loaded the restored song and the engine has not reported it yet: a failed load
    /// gives it back as `pick`, so Play tries again.
    var started: TrackRef?
    /// Another song is loading over the restored one: a failed load rolls back to it, and it
    /// comes back as `pick`, still not loaded (Codex on #895).
    var parked: TrackRef?
    /// CLA-338: Play came while the spot waited: the song plays once it is found.
    var playOnRestore = false
    /// When that Play came (`AppState.resumePlayWait` later, Shuffle Songs plays instead).
    var playAskedAt = 0.0
    /// CLA-348: the restored song's list, read quietly after the song shows so "N of M" fills
    /// in (`resumeListRead`). Nil once it answered (songs or none) or the song left the screen.
    var list: String?
    /// That read's token while it runs.
    var listToken: Int?
    /// That read failed: tried again when the network comes back or the app comes to the front.
    var listFailed = false
    /// Codex on #921: the playlist list was read for it once (a Mac restart has no read-ahead).
    var rowsAsked = false
}

extension AppState {
    /// CLA-338: how long an early Play waits for the last run's song before Shuffle Songs plays.
    static let resumePlayWait = 2.0
    /// CLA-338: an early Play waited `resumePlayWait`: the tick loop sends a `.tick` (`tickDue`).
    public func resumePlayDue(at now: Double) -> Bool {
        resumeBox.value.playOnRestore && now >= resumeBox.value.playAskedAt + Self.resumePlayWait
    }
    /// CLA-331: the spot from the last run that waits to show. The Store sets it at launch.
    public var resumeWaiting: ResumeSpot? {
        get { resumeBox.value.waiting }
        set { resumeBox.value.waiting = newValue }
    }
    /// CLA-415: the read of the last run's song runs now.
    var resumeSongComes: Bool { resumeBox.value.waiting != nil && resumeBox.value.reading }
    /// CLA-331: the song on screen came back from the last run and is not loaded yet. Play
    /// loads it at its place; nothing else starts it (no lock card, no analytics until then).
    public var resumePick: TrackRef? { resumeBox.value.pick }
}

/// CLA-331: the spot from the last run comes back paused, once its song is known. Runs after
/// each action. It waits for the sign-in, the main menu and the network; one read at a time. A
/// song on screen first (Spotify's own, a pick) or another service drops it.
func resumeStep(_ s: inout AppState, _ action: Action) -> [Effect] {
    var r = s.resumeBox.value
    // The restored song left the screen, or plays: Play acts as before.
    if let pick = r.pick, s.current != pick || s.isPlaying {
        r.pick = nil
        if s.loadPending, s.beforeLoad?.current == pick { r.parked = pick }
    }
    if let parked = r.parked, !s.loadPending || s.beforeLoad?.current != parked { r.parked = nil }  // the load ended
    // CLA-338: an early Play is forgotten when no music may start by itself: signed out, the pay
    // screen is up, or another song or nothing is waiting any more. The app leaving the front
    // forgets it in `reduce` (`.appInactive` ends there).
    // A newer start that waits for its songs (a list, Shuffle Songs, a Cover Flow album) wins too
    // (Codex on #905). Only a live one: MENU back from the waiting list leaves its token behind,
    // and that read can no longer start anything (Codex on #907).
    let waitingTop = s.top.loading && (s.startToken == s.top.token || s.shuffleToken == s.top.token)
    let newerStart = waitingTop || s.startOnCovers
    if r.playOnRestore, !s.signedIn || s.payGated || r.waiting == nil || s.current != nil || newerStart {
        r.playOnRestore = false
    }
    if let started = r.started, s.current != started || !s.loadPending { r.started = nil }  // the load ended
    // Signed out (an expired session, a log out): a read still on its way is from that session.
    if !s.signedIn { r.reading = false }
    var fx: [Effect] = []
    if let spot = r.waiting {
        if s.current != nil || spot.service != s.service || !spot.canPlayBack {
            r.waiting = nil; r.reading = false; r.failed = false
        } else {
            if action == .activated || action == .offline(false) { r.failed = false }
            if !r.reading, !r.failed, s.signedIn, s.setupDone, !s.offline, s.stack.first?.screen == .main {
                r.reading = true
                fx.append(.readResumeSong(list: spot.list, track: spot.track))
            }
        }
    }
    if r != s.resumeBox.value { s.resumeBox.value = r }
    return fx
}

/// CLA-348 (Jason 22:32 JST 12-15): the restored song shows from a one-song read (CLA-338), so
/// its list is not known and "N of M" has no count. Runs after each action: once the song
/// shows, its list reads quietly with the read-ahead's path (`.readArtTracks`), one read at a
/// time, never while a song loads. A playlist that is no known row yet (a Mac restart) first
/// reads the playlist list once. On the phone it waits for the albums list, the All list and
/// the playlist list, then goes before the read-ahead's later keys. A failed read is tried
/// again when the network comes back or the app comes to the front.
func resumeListRead(_ s: inout AppState, _ action: Action) -> [Effect] {
    var r = s.resumeBox.value
    // The song left the screen, or its list came in another way (an open, a reread).
    if let list = r.list, s.current?.playlist != list || s.loadedTracks.contains(list) {
        r.list = nil; r.listToken = nil; r.listFailed = false; r.rowsAsked = false
    }
    if let token = r.listToken, let list = r.list, s.artReads[list] != token { r.listToken = nil }  // dropped by a reset
    if action == .activated || action == .offline(false) { r.listFailed = false; r.rowsAsked = false }
    var fx: [Effect] = []
    if let list = r.list, r.listToken == nil, !r.listFailed, listReadMayStart(s, list) {
        if s.library.contains(where: { $0.id == list }) || Playlist.isHidden(list) {
            s.artTok += 1; s.artReads[list] = s.artTok
            r.listToken = s.artTok
            fx.append(.readArtTracks(token: s.artTok, playlist: list))
        } else if !s.playlistsLoaded, !r.rowsAsked {
            // Not a known row yet: the playlist list reads quietly first, once, as a reread does.
            r.rowsAsked = true
            s.refreshing.insert(AppState.readKey(.playlists))
            fx.append(.refreshPlaylists)
        }
    }
    if r != s.resumeBox.value { s.resumeBox.value = r }
    return fx
}

private func listReadMayStart(_ s: AppState, _ list: String) -> Bool {
    // One read at a time: none runs (a cover read, the read-ahead's, Search's, a reread), no
    // list opens, and no song loads.
    guard s.signedIn, s.setupDone, !s.offline, s.stack.first?.screen == .main, !s.loadPending,
        s.artReads.isEmpty, s.refreshing.isEmpty, s.coverReads.running.isEmpty, !s.stack.contains(where: \.loading) else { return false }
    guard s.features.readAhead && s.words.libraryRows else { return true }
    let ahead = s.readAheadBox.value
    func done(_ key: String) -> Bool { s.loadedTracks.contains(key) || ahead.skipped.contains(key) }
    let playlists = AppState.readKey(.playlists)
    return done(s.albumsList) && (!s.albumsHaveAll || done(Playlist.allSongsID))
        && (s.playlistsLoaded || ahead.skipped.contains(playlists))
}
