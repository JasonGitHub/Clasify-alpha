import Foundation

/// iPhone first run "Fade in" (mock 26; Jason's build OK 05:55 JST 12-18, Designer 2 thread;
/// spec first-run-build-spec.md). After Allow, a pen of light writes "Music" while the person's
/// covers flow on the silk. Covers flow (Jason's build OK 12:26 JST 12-19, mock chip 10, spec
/// covers-flow-build-spec.md): the flow says "You’re all set" when the app is ready (`readyAt`),
/// at the earliest `setMin` and at the latest `setCap` after Allow, and fades to the main menu
/// `doorsAfter` later. All times are state times (`now`), so the skin only draws them. On the
/// heap (`AppState.firstRunBox`).
public struct FirstRunFlow: Equatable, Sendable {
    /// Allow: the writing starts (phase 4). nil when the flow did not start.
    public var startAt: Double?
    /// Covers flow: the five parts of "ready" (CTO list 12-19). A part that failed or was not
    /// started (offline, no read ahead) counts as ended. The first library read ended and setup
    /// is done.
    public var libraryAt: Double?
    /// The playlist list is in with its covers (its first song's, for a playlist with none): the
    /// list came with a cover for each playlist, or it came again (the late song covers' one
    /// reread), or the All list came (it reads every playlist's songs).
    public var playlistsAt: Double?
    /// The first main menu's covers (`menuCovers`, 8 at most) are on disk, or their loads failed.
    public var menuCoversAt: Double?
    /// The first main menu's covers, asked once the library, the playlists and the All list are
    /// in, with the seed the main menu keeps when it opens (`menuSeed`).
    public var menuCovers: [String]?
    public var menuSeed: Int?
    /// The All read was not started at Allow (offline, no read ahead): it counts as ended.
    public var allSkipped = false
    /// The flow faded to the main menu before the first library read ended (the 12 s cap): that
    /// read's token, so its late answer still fills the library, with no error screen.
    public var lateRead: Int?
    /// #1264: the read that a Center press on the built "Can’t reach" screen started after the
    /// flow (the retry), while the main menu waits for it in its loading look.
    public var retryRead: Int?
    /// #1264 point 5: the retry reads that MENU left (back to "Can’t reach"). Their late answers
    /// keep their songs but change no screen.
    public var leftRetries: Set<Int> = []
    /// A retry ran (`firstRunRetry`): the main menu draws its rows with the list-loading look
    /// for the rest of the session, so its rows can arrive when the read ends.
    public var retried = false
    /// The first read failed (or the phone was offline): the flow fades out to the built error
    /// screen at the end of the writing, with no "You’re all set" (CTO, case 7).
    public var failedAt: Double?
    /// A center press after "You’re all set" starts the exit at once (CTO, case 12).
    public var skipAt: Double?
    /// The cover IDs of the first-run tiles, in order: the small albums read at Allow
    /// (`Effect.firstRunCovers`), else the covers of the first read's songs. One per album.
    public var covers: [String] = []
    /// The album key of each of `covers` (`FirstRunAlbum.key`): name + artist.
    public var keys: [String] = []
    /// When the All read at Allow answered, and whether it failed. Also the "cover list" part of
    /// ready: the All read answers only after its catalog cover reads ended (`AppleMusicReads.tracks`).
    public var allAt: Double?
    public var allFailed = false
    /// The keys in `keys` that only the All read gave (they stay after the first read's).
    public var allKeys: [String] = []
    /// When the first covers came, for the log line.
    public var coversAt: Double?
    /// The tick at `exitAt` ran: the menu (or the error screen) is on the stack.
    public var exited = false
    /// PR B: when the opening started (one line of light draws the device): a launch that opens
    /// Hello, or the first launch ever as the device arrives. Hello's clock starts after it.
    public var openingAt: Double?

    public init(startAt: Double? = nil) { self.startAt = startAt }

    /// The library albums the small read counted (at most `coverLimit`), 0 before it answered.
    public var libraryAlbums = 0

    /// `covers` with their keys.
    var albums: [FirstRunAlbum] {
        zip(covers, keys).map { FirstRunAlbum(cover: $0, key: $1) }
    }

    /// Mock 26 (`mock-26-app.js`): the pen writes from 1.15 s for `read` - 2.6 s (`READ`).
    public static let read = 5.8
    /// Covers flow (mock chip 10 `WDONE`, `CAP`): the writing ends at `writeDone`; "You’re all set"
    /// (`SET`) shows when the app is ready, at the earliest `setMin` and at the latest `setCap`; the
    /// fade (`DOORS`) starts `doorsAfter` later and ends `exit` later (the covers out in 0.6 s, the
    /// word from +0.2 s in 1.0 s, the main menu in from +1.0 s in 1.15 s).
    public static let writeDone = 4.35, setMin = writeDone + 0.6, setCap = 12.0, doorsAfter = 1.5, exit = 2.15
    /// The albums the small read at Allow asks for: more than the covers flow has slots
    /// (`FirstMusic.slots`, 90), so no album needs to show twice (first run v2: 103).
    public static let coverLimit = 103
    /// Plan C: the library songs the small read takes, to find its albums in (one song each).
    public static let songLimit = 300

    /// First run 120 (Jason "2 yes figure it out", 12-18): the iPhone asks the screen for 120 Hz
    /// while the first run moves (`AppState.firstRunFastUntil`). Hello's part: its opening
    /// (`FirstHello.opening`), then the writing and the slow camera until it rests at 4.0 s, and
    /// the tip's glow (`FirstHello.glowAt` + 0.4 is the "hello" log phase): 4.4 s. After that
    /// Hello waits for a press with only the slow silk, at the built rate.
    public static let opening = 1.75, helloFast = 4.4
    /// The flow's part ends at `doneAt` (the fade's end), and never later than this after Allow
    /// (a library that never answers): so the request cannot stick.
    public static let fastCap = 30.0

    /// The end of the writing.
    public var writeEnd: Double? { startAt.map { $0 + Self.writeDone } }
    /// The app is ready: the last of the five parts ended. nil while one still runs.
    public var readyAt: Double? {
        guard let libraryAt, let playlistsAt, let allAt, let menuCoversAt else { return nil }
        return max(libraryAt, playlistsAt, allAt, menuCoversAt)
    }
    /// "You’re all set" shows from here: when the app is ready, at the earliest `setMin` and at
    /// the latest `setCap` after Allow (so it is always known: the cap, until ready comes
    /// sooner). nil after a failure.
    public var allSetAt: Double? {
        guard let startAt, failedAt == nil else { return nil }
        let ready = readyAt.map { $0 - startAt } ?? .infinity
        return startAt + max(Self.setMin, min(ready, Self.setCap))
    }
    /// "You’re all set" came from the cap, not from ready (log only).
    public var capped: Bool {
        guard let startAt else { return false }
        return readyAt.map { $0 - startAt > Self.setCap } ?? true
    }
    /// The fade starts here (`DOORS`): `doorsAfter` after "You’re all set", or at once on a
    /// Center press after it. After a failed first read: at the end of the writing's `setMin`, or
    /// when it failed (no "You’re all set").
    public var exitAt: Double? {
        guard let startAt else { return nil }
        if let failedAt { return max(startAt + Self.setMin, failedAt) }
        guard let allSetAt else { return nil }
        let at = allSetAt + Self.doorsAfter
        return skipAt.map { min($0, at) } ?? at
    }
    /// The exit fade has ended.
    public var doneAt: Double? { exitAt.map { $0 + Self.exit } }

    /// The cover loader holds the flow's covers (`covers`, `menuCovers`) at `now`, so the NSCache
    /// cannot drop a cover the flow still draws: from Allow until the exit fade ends (`doneAt`).
    /// Set 139 fault 1: let go at `exited`, the covers the fade still drew loaded again and again.
    public func holdsCovers(at now: Double) -> Bool {
        guard startAt != nil else { return false }
        return !exited || doneAt.map { now < $0 } == true
    }

    /// Covers flow (log only: times, no names): once, as the fade starts, each part of ready in ms
    /// from Allow ("-": not ended), ready, "You’re all set", and whether the cap set it.
    public func readyLine(before: FirstRunFlow) -> String? {
        guard exited, !before.exited, let startAt else { return nil }
        func ms(_ at: Double?) -> String { at.map { "\(Int((max(0, $0 - startAt) * 1000).rounded())) ms" } ?? "-" }
        let all = ms(allAt) + (allSkipped ? " (not started)" : allFailed ? " (failed)" : "")
        let parts = "library \(ms(libraryAt)), playlists \(ms(playlistsAt)), all \(all), cover list \(ms(allAt)), "
            + "menu covers \(ms(menuCoversAt))"
        if failedAt != nil { return "first run ready: first read failed at \(ms(failedAt)); \(parts)" }
        return "first run ready: \(parts), ready \(ms(readyAt)), all set \(ms(allSetAt)), capped \(capped ? "yes" : "no")"
    }
}

extension AppState {
    /// The first run's flow (iPhone). Empty when it did not start.
    public var firstRun: FirstRunFlow { firstRunBox.value }

    /// `Features.firstRunFade`, or a test's override (`firstRunFadeOn`).
    public var firstRunFade: Bool { Self.firstRunFadeOn ?? features.firstRunFade }

    /// PR B: this Hello opens with the device drawn by a line of light. A Hello that starts
    /// later (a sign-out back to Hello) does not draw the device again.
    public var helloOpens: Bool {
        firstRunFade && firstRunBox.value.openingAt.map { $0 == helloAt } == true
    }
    /// First run 120: the time (this state's clock, `Dependencies.now`) until which the first
    /// run asks for 120 Hz, or nil: it asks nothing now. Always a time, so it never sticks:
    /// - the flow, from Allow to the end of its fade (`doneAt`: the main menu, or the built error
    ///   screen after a failed first read), at most `fastCap` after Allow;
    /// - Hello, from the moment the device lands (`arrived`), for its opening and `helloFast`.
    /// A sign-out (an account change) empties the flow, so its part ends at once.
    public func firstRunFastUntil(at now: Double) -> Double? {
        guard firstRunFade else { return nil }
        let flow = firstRunBox.value
        if let startAt = flow.startAt {
            let until = min(flow.doneAt ?? .infinity, startAt + FirstRunFlow.fastCap)
            return now < until ? until : nil
        }
        guard top.screen == .hello, arrived else { return nil }
        let until = helloAt + (helloOpens ? FirstRunFlow.opening : 0) + FirstRunFlow.helloFast
        return now < until ? until : nil
    }

    /// A test's override of `Features.firstRunFade`, for its own task only: the built setup stays
    /// tested on the phone with it off. A task local, not a state field: a bigger `AppState`
    /// overflows the macOS test threads' stack (CLA-306).
    @TaskLocal public static var firstRunFadeOn: Bool?

    /// The flow runs: it started, and its read did not fail. The built setup timers (the names
    /// hold, the "You’re all set" beat) do not run then.
    var firstRunRuns: Bool {
        firstRunFade && firstRunBox.value.startAt != nil && firstRunBox.value.failedAt == nil
    }

    /// The flow's exit is due. The app sends `.tick`. "You’re all set" needs no tick: the skin
    /// draws it from `allSetAt`.
    public func firstRunDue(at now: Double) -> Bool {
        let flow = firstRunBox.value
        guard firstRunFade, !flow.exited, let exitAt = flow.exitAt else { return false }
        return now >= exitAt
    }

    /// "You’re all set" shows (the bottom line's words).
    public func firstRunSaysAllSet(at now: Double) -> Bool {
        firstRunBox.value.allSetAt.map { now >= $0 } ?? false
    }
}

extension ReducerRun {
    /// Allow on the iPhone: the first read's screen shows the flow, and the small covers read
    /// starts (CTO 21:00 UTC 12-17: the full song read can end after the writing on a big library).
    /// PR B: Hello starts at a launch (or as the device arrives): the opening plays first.
    @inline(never) mutating func firstRunOpens() {
        guard s.firstRunFade, top.screen == .hello else { return }
        s.firstRunBox.value.openingAt = now
    }

    @inline(never) mutating func startFirstRun() {
        guard s.firstRunFade, top.screen == .yourMusic, !s.setupDone else { return }
        var flow = FirstRunFlow(startAt: now)
        flow.openingAt = s.firstRunBox.value.openingAt
        s.firstRunBox.value = flow
        fx.append(.firstRunCovers(limit: FirstRunFlow.coverLimit))
    }

    /// Jason "1 ok" (16:56 JST 12-18): at Allow the All list (library + playlist songs) reads too,
    /// the same quiet read the main menu starts later (`readAheads`), so its playlist covers can
    /// ride in on the first run and the menu's lists are ready sooner. Its answer is kept as
    /// any quiet read's (`.artTracksRead`), so the menu does not read it again.
    @inline(never) mutating func startFirstRunAllRead() {
        let all = Playlist.allSongsID
        guard s.firstRunRuns else { return }
        if s.loadedTracks.contains(all) { s.firstRunBox.value.allAt = now; return }  // in already
        guard s.artReads[all] == nil else { return }  // its answer is on the way
        guard s.features.readAhead, s.words.libraryRows, !s.offline else {
            // Covers flow: not started counts as ended, so "You’re all set" does not wait for it.
            s.firstRunBox.value.allAt = now; s.firstRunBox.value.allSkipped = true
            return
        }
        s.artTok += 1; s.artReads[all] = s.artTok
        fx.append(.readArtTracks(token: s.artTok, playlist: all))
    }

    /// The All read at Allow answered (`tracks` nil: it failed): the time for the log line.
    @inline(never) mutating func firstRunAllAnswered(_ tracks: [Track]?) {
        guard s.firstRunRuns, !s.firstRunBox.value.exited, s.firstRunBox.value.allAt == nil else { return }
        s.firstRunBox.value.allAt = now
        s.firstRunBox.value.allFailed = tracks == nil
        firstRunPlaylists(allIn: true)  // it read every playlist's songs: their covers are known
    }

    /// Covers flow: the "playlists with covers" part of ready (`FirstRunFlow.playlistsAt`), looked
    /// at when the playlist list comes (`again`: it came before in this flow), when it failed
    /// (`failed`), at Allow, and when the All list came (`allIn`).
    @inline(never) mutating func firstRunPlaylists(again: Bool = false, failed: Bool = false, allIn: Bool = false) {
        guard s.firstRunRuns, !s.firstRunBox.value.exited, s.firstRunBox.value.playlistsAt == nil else { return }
        guard s.playlistsLoaded || failed else { return }
        let lists = s.library.filter { !Playlist.isHidden($0.id) && !Album.isID($0.id) }
        // The All read ended (now or before the list came, also failed or not started): it was
        // the last chance for the covers (Codex P2).
        let allEnded = allIn || s.firstRunBox.value.allAt != nil
        if failed || again || allEnded || lists.allSatisfy({ $0.coverID != nil }) { s.firstRunBox.value.playlistsAt = now }
    }

    /// Covers flow: once the library, the playlists and the All list are in, the first main
    /// menu's covers are picked (with the seed the main menu keeps when it opens) and the app
    /// loads them (`Effect.firstRunMenuCovers`); with none to load, the part ends at once.
    @inline(never) mutating func firstRunAskMenuCovers() {
        let flow = s.firstRunBox.value
        guard s.firstRunRuns, !flow.exited, flow.menuCovers == nil,
              flow.libraryAt != nil, flow.playlistsAt != nil, flow.allAt != nil else { return }
        s.artSeed = env.random(1 << 30)
        s.artRow = s.rows(for: Frame(screen: .main)).first
        s.artSkip = []; s.artAvoid = nil; s.artPicked = nil
        s.refreshArt()
        var seen = Set<String>()
        // The covers the phone's main menu draws: the large one, else the small one (as
        // `ArtworkLoader.heldMainCovers` with `largeCovers`).
        let covers = s.mainArt.compactMap { $0.largeCoverID ?? $0.coverID }.filter { seen.insert($0).inserted }
        s.firstRunBox.value.menuCovers = covers
        s.firstRunBox.value.menuSeed = s.artSeed
        if covers.isEmpty {
            s.firstRunBox.value.menuCoversAt = now
        } else {
            fx.append(.firstRunMenuCovers(covers))
        }
    }

    /// The first main menu's covers are on disk, or their loads failed.
    @inline(never) mutating func firstRunMenuCoversLoaded() {
        let flow = s.firstRunBox.value
        guard s.firstRunRuns, flow.menuCovers != nil, flow.menuCoversAt == nil else { return }
        s.firstRunBox.value.menuCoversAt = now
    }

    /// The main menu opens from the flow with the covers it loaded: it keeps their seed.
    @inline(never) mutating func firstRunKeepsMenuSeed() -> Bool {
        let flow = s.firstRunBox.value
        return s.firstRunFade && flow.exited && flow.menuSeed != nil && flow.menuSeed == s.artSeed
    }

    /// The first library read answered after the flow faded to the main menu (the cap): the
    /// library is in, setup is done, and a failure shows no error screen (CTO 12-19).
    @inline(never) mutating func firstRunLateRead(ok: Bool) {
        s.firstRunBox.value.lateRead = nil
        guard ok && !s.offline else { return }
        endFirstRead()
        // Codex P2: the tour starts as the main menu opens from setup (`tour()` in the reducer);
        // the cap opened it before setup was done, so it starts now, on the main menu.
        let steps: Set<Hint> = [.tourPlay, .tourNext, .tourMenu]
        if s.setupDone, !s.tourOn, s.top.screen == .main, s.hintsDone.isDisjoint(with: steps) {
            s.tourOn = true; s.tourRestAt = now
        }
    }

    /// #1264 (Jason's OK 15:25 JST 12-24; spec design-review/iphone-cx/retry-cant-reach): Center
    /// on the built "Can’t reach" screen after the flow (the retry). The iPhone shows the main
    /// menu's places in the list-loading look at once, never the Mac's setup screen, while the
    /// first read runs again. False where the built retry runs (the Mac, and before the flow ended).
    @inline(never) mutating func firstRunRetry() -> Bool {
        guard s.firstRunFade, top.screen == .yourMusic, top.error, !s.setupDone,
            s.firstRunBox.value.startAt != nil, s.firstRunBox.value.exited
        else { return false }
        s.tok += 1
        s.stack = [Frame(screen: .main, loading: true, token: s.tok)]
        s.firstRunBox.value.retryRead = s.tok
        s.firstRunBox.value.retried = true
        fetch(.yourMusic)
        return true
    }

    /// #1264 point 5 (Jason chose "Yes, MENU goes back" 15:35 JST 12-26): MENU while the main
    /// menu waits for the retry's read shows the built "Can’t reach" screen again, as MENU goes
    /// back in the other lists. The read runs on; its answer keeps its songs and changes no screen
    /// (`leftRetries`). False everywhere else (the Mac's retry never sets `retryRead`).
    @inline(never) mutating func firstRunRetryBack() -> Bool {
        guard let read = s.firstRunBox.value.retryRead, top.screen == .main, top.loading, top.token == read else { return false }
        s.firstRunBox.value.retryRead = nil
        s.firstRunBox.value.leftRetries.insert(read)
        var frame = Frame(screen: .yourMusic, token: read)
        frame.error = true
        s.stack = [frame]
        return true
    }

    /// The retry's read (`firstRunRetry`) answered. It worked: setup is done and the menu's rows
    /// arrive over the shapes; no "You’re all set", and the playlists are not waited for. It
    /// failed, or the phone is offline: the built "Can’t reach" screen again.
    @inline(never) mutating func firstRunRetryAnswered(ok: Bool) {
        s.firstRunBox.value.retryRead = nil
        guard ok && !s.offline else {
            var frame = Frame(screen: .yourMusic, token: top.token)
            frame.error = true
            s.stack = [frame]
            return
        }
        top.loading = false; top.error = false; top.failStatus = nil
        s.setupDone = true
        // The tour starts as the main menu opens from setup, as after the first run.
        let steps: Set<Hint> = [.tourPlay, .tourNext, .tourMenu]
        if !s.tourOn, s.hintsDone.isDisjoint(with: steps) { s.tourOn = true; s.tourRestAt = now }
    }

    /// The small covers read answered. Its covers come first: they lead the tiles.
    @inline(never) mutating func firstRunCovers(_ albums: [FirstRunAlbum], albums count: Int = 0) {
        guard s.firstRunFade, s.firstRunBox.value.startAt != nil, !s.firstRunBox.value.exited else { return }
        if count > s.firstRunBox.value.libraryAlbums { s.firstRunBox.value.libraryAlbums = min(count, FirstRunFlow.coverLimit) }
        guard !albums.isEmpty else { return }
        // An album already known keeps its cover (a tile may show it): only its place moves up,
        // so the same album never comes back under a second cover (Codex P2).
        let known = Dictionary(s.firstRunBox.value.albums.map { ($0.key, $0.cover) }) { first, _ in first }
        let leading = albums.map { album in known[album.key].map { FirstRunAlbum(cover: $0, key: album.key) } ?? album }
        setFirstRunAlbums(leading + s.firstRunBox.value.albums)
        if s.firstRunBox.value.coversAt == nil { s.firstRunBox.value.coversAt = now }
    }

    /// The first read's songs: their covers fill the tiles after those of the small read. The All
    /// read's (`all`) come after both, also when the All read answers first.
    @inline(never) mutating func firstRunSongCovers(_ tracks: [Track], all: Bool = false) {
        guard s.firstRunRuns, !s.firstRunBox.value.exited else { return }
        let songs = tracks.compactMap(FirstRunAlbum.init)
        guard !songs.isEmpty else { return }
        var flow = s.firstRunBox.value
        let later = Set(flow.allKeys)
        let lead = flow.albums.filter { !later.contains($0.key) }, tail = flow.albums.filter { later.contains($0.key) }
        if all {
            setFirstRunAlbums(lead + tail + songs)
            flow = s.firstRunBox.value
            let first = Set(lead.map(\.key))
            flow.allKeys = flow.keys.filter { !first.contains($0) }
            s.firstRunBox.value = flow
        } else {
            // An album the All read gave keeps its cover (a tile may show it): only its place moves
            // up, so it never shows twice under a second cover (Codex P2 on #1033).
            let known = Dictionary(tail.map { ($0.key, $0.cover) }) { first, _ in first }
            let songs = songs.map { album in known[album.key].map { FirstRunAlbum(cover: $0, key: album.key) } ?? album }
            setFirstRunAlbums(lead + songs + tail)
            let first = Set((lead + songs).map(\.key))
            s.firstRunBox.value.allKeys.removeAll { first.contains($0) }
        }
        if s.firstRunBox.value.coversAt == nil { s.firstRunBox.value.coversAt = now }
    }

    /// The first read ended: setup is done. True when the flow runs, so the built beat does not.
    @inline(never) mutating func firstRunReady() -> Bool {
        guard s.firstRunRuns else { return false }
        if s.firstRunBox.value.libraryAt == nil { s.firstRunBox.value.libraryAt = now }  // a late second answer keeps the time
        return true
    }

    /// The first read failed, or the phone is offline: the flow fades out to the built error
    /// screen at the end of the writing (CTO, case 7).
    @inline(never) mutating func firstRunFailed() {
        guard s.firstRunRuns, !s.firstRunBox.value.exited else { return }
        s.firstRunBox.value.failedAt = now
    }

    /// Center on the flow. Nothing while the writing runs (the spec: it always runs its full time)
    /// or while it waits for the library. After "You’re all set" the exit starts at once, as the
    /// built "You’re all set" goes on at once (CTO, case 12). True when the flow took the press.
    @inline(never) mutating func firstRunCenter() -> Bool {
        guard top.screen == .yourMusic, s.firstRunRuns, !s.firstRunBox.value.exited else { return false }
        if s.firstRunSaysAllSet(at: now) {
            s.firstRunBox.value.skipAt = now
            firstRunExit()
        }
        return true
    }

    /// A failed read while the writing still runs: the error screen is not shown yet, so a
    /// Center press does not retry. The retry comes once the flow has faded out (Codex P2).
    @inline(never) mutating func firstRunCoversError() -> Bool {
        let flow = s.firstRunBox.value
        return top.screen == .yourMusic && s.firstRunFade && flow.startAt != nil && flow.failedAt != nil && !flow.exited
    }

    /// The exit: the main menu, with the fade (`NavMove.fade`), or after a failure the built
    /// error screen stays and the flow fades out over it. Only from the first read's screen: a
    /// screen that took its place (an account change's access or login screen) stays (Codex on
    /// set #1011).
    @inline(never) mutating func firstRunExit() {
        guard s.firstRunDue(at: now) else { return }
        s.firstRunBox.value.exited = true
        if s.firstRunBox.value.failedAt == nil && top.screen == .yourMusic {
            if top.loading { s.firstRunBox.value.lateRead = top.token }  // the cap: the read goes on
            s.stack = [Frame(screen: .main)]
        }
    }

    /// The flow runs (`AppState.firstRunRuns`), read in its own frame: a computed `AppState`
    /// read copies the whole state into the caller's debug stack frame (CLA-350).
    @inline(never) mutating func firstRunRunsNow() -> Bool { s.firstRunRuns }

    /// The move from the first read's screen to the main menu is the flow's exit (a fade). PR C:
    /// so is the move from Hello to the first read's screen at Allow: the flow draws Hello letting
    /// go of its light, so Hello must not slide away.
    @inline(never) mutating func firstRunFades(from screen: Screen) -> Bool {
        guard s.firstRunFade else { return false }
        if screen == .yourMusic && top.screen == .main { return true }
        return screen == .hello && top.screen == .yourMusic && s.firstRunBox.value.startAt != nil && !s.firstRunBox.value.exited
    }

    private mutating func setFirstRunAlbums(_ albums: [FirstRunAlbum]) {
        let kept = Self.unique(albums, limit: FirstRunFlow.coverLimit)
        s.firstRunBox.value.covers = kept.map(\.cover)
        s.firstRunBox.value.keys = kept.map(\.key)
    }

    /// The albums once each (by cover and by name + artist), in order, at most `limit`.
    static func unique(_ albums: [FirstRunAlbum], limit: Int) -> [FirstRunAlbum] {
        var covers = Set<String>(), keys = Set<String>(), out: [FirstRunAlbum] = []
        for album in albums where out.count < limit && !covers.contains(album.cover) && !keys.contains(album.key) {
            covers.insert(album.cover); keys.insert(album.key)
            out.append(album)
        }
        return out
    }
}
