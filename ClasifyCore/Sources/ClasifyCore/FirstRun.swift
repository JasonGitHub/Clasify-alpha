import Foundation

/// iPhone first run "Fade in" (mock 26; Jason's build OK 05:55 JST 12-18, Designer 2 thread;
/// spec first-run-build-spec.md). After Allow, a pen of light writes "Music" while the person's
/// covers ride in on the silk. The writing always runs `read` seconds. The flow then holds until
/// the first library read ended, says "You’re all set", and fades to the main menu. All times are
/// state times (`now`), so the skin only draws them. On the heap (`AppState.firstRunBox`).
public struct FirstRunFlow: Equatable, Sendable {
    /// Allow: the writing starts (phase 4). nil when the flow did not start.
    public var startAt: Double?
    /// The first library read ended and setup is done.
    public var readyAt: Double?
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
    /// When the first covers came, for the log line.
    public var coversAt: Double?
    /// The tick at `exitAt` ran: the menu (or the error screen) is on the stack.
    public var exited = false
    /// PR B: when the opening started (one line of light draws the device): a launch that opens
    /// Hello, or the first launch ever as the device arrives. Hello's clock starts after it.
    public var openingAt: Double?

    public init(startAt: Double? = nil) { self.startAt = startAt }

    /// `covers` with their keys.
    var albums: [FirstRunAlbum] {
        zip(covers, keys).map { FirstRunAlbum(cover: $0, key: $1) }
    }

    /// Mock 26 (`mock-26-app.js`): the writing (`READ`), "You’re all set" after it (`SET`), the calm
    /// hold (`HOLD`), the exit fade (1.0 s out, the menu in from +0.45 s over 1.15 s).
    public static let read = 5.8, setAfter = 0.3, hold = 2.3, exit = 1.6
    /// The spec: a late library shows "You’re all set" this long before the exit.
    public static let allSetHold = 1.5
    /// First run v2: the tile places along "Music" (Jason's handwriting, tiles 7.5 every 1.22 x
    /// 7.5 with no second tile on a retraced stem; the i dot is a light, not a tile) and the covers
    /// riding the silk. `FirstMusic` draws them; a skin test checks the counts.
    public static let tilePlaces = 77, riders = 26
    /// The albums the small read at Allow asks for: one for each tile place and each rider, so
    /// no album needs to show twice (first run v2; was 60).
    public static let coverLimit = tilePlaces + riders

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
    public var writeEnd: Double? { startAt.map { $0 + Self.read } }
    /// "You’re all set" shows from here; nil while the library is not ready, or after a failure.
    public var allSetAt: Double? {
        guard let startAt, let readyAt, failedAt == nil else { return nil }
        return max(startAt + Self.read + Self.setAfter, readyAt)
    }
    /// The exit fade starts here; nil while the flow waits for the library.
    public var exitAt: Double? {
        guard let startAt else { return nil }
        if let failedAt { return max(startAt + Self.read, failedAt) }
        guard let allSetAt else { return nil }
        let at = max(startAt + Self.read + Self.hold, allSetAt + Self.allSetHold)
        return skipAt.map { min($0, at) } ?? at
    }
    /// The exit fade has ended.
    public var doneAt: Double? { exitAt.map { $0 + Self.exit } }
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

    /// The small covers read answered. Its covers come first: they lead the tiles.
    @inline(never) mutating func firstRunCovers(_ albums: [FirstRunAlbum]) {
        guard s.firstRunFade, s.firstRunBox.value.startAt != nil, !s.firstRunBox.value.exited, !albums.isEmpty else { return }
        // An album already known keeps its cover (a tile may show it): only its place moves up,
        // so the same album never comes back under a second cover (Codex P2).
        let known = Dictionary(s.firstRunBox.value.albums.map { ($0.key, $0.cover) }) { first, _ in first }
        let leading = albums.map { album in known[album.key].map { FirstRunAlbum(cover: $0, key: album.key) } ?? album }
        setFirstRunAlbums(leading + s.firstRunBox.value.albums)
        if s.firstRunBox.value.coversAt == nil { s.firstRunBox.value.coversAt = now }
    }

    /// The first read's songs: their covers fill the tiles after those of the small read.
    @inline(never) mutating func firstRunSongCovers(_ tracks: [Track]) {
        guard s.firstRunRuns, !s.firstRunBox.value.exited else { return }
        let songs = tracks.compactMap(FirstRunAlbum.init)
        guard !songs.isEmpty else { return }
        setFirstRunAlbums(s.firstRunBox.value.albums + songs)
        if s.firstRunBox.value.coversAt == nil { s.firstRunBox.value.coversAt = now }
    }

    /// The first read ended: setup is done. True when the flow runs, so the built beat does not.
    @inline(never) mutating func firstRunReady() -> Bool {
        guard s.firstRunRuns else { return false }
        if s.firstRunBox.value.readyAt == nil { s.firstRunBox.value.readyAt = now }  // a late second answer keeps the time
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
        if s.firstRunBox.value.failedAt == nil && top.screen == .yourMusic { s.stack = [Frame(screen: .main)] }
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
