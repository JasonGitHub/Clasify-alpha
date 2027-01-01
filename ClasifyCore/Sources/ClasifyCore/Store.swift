import Observation

/// Playback engine (the Spotify desktop app, controlled through Spotify Connect, in 1.0). Code above it doesn't know which engine is playing.
/// The engine reports `.position`, `.trackEnded`, `.trackChanged`, `.adopted`, `.playbackFailed` and `.loadFailed` back to the store,
/// each with the generation of the newest `load`, `seek`, `next` or `prev`.
/// It reports only the state of its own device and context, so playback that the user moves elsewhere is not followed.
@MainActor
public protocol Player: AnyObject {
    /// Report `.position` and `.trackEnded` for this load with the same `generation`.
    /// `context` is the playlist ID (a Spotify URI, or `Playlist.likedSongsID`), or nil.
    func load(trackID: String, context: String?, autoplay: Bool, generation: Int)
    /// CLA-331: the same load, starting at `at` seconds (nil: the start), so no sound comes from
    /// before that place. The default loads, then seeks.
    func load(trackID: String, context: String?, autoplay: Bool, at: Double?, generation: Int)
    /// CLA-438: the app opened and shows this song paused. The engine may get it ready, so a later
    /// load of it starts faster. It plays and reports nothing. The default does nothing.
    func prepareAtOpen(trackID: String, context: String?, at: Double?)
    func pause()
    func resume()
    func stop()
    /// Skip within the playing context. Report the new track with `.trackChanged` and this `generation`.
    func next(generation: Int)
    func prev(generation: Int)
    /// The engine keeps the newest value and applies it to its own device before it plays.
    /// It may skip a value that it already applied, and it never changes another device.
    func setShuffle(_ on: Bool)
    func setRepeat(_ mode: RepeatMode)
    /// Report later `.position` and `.trackEnded` with this `generation`.
    func seek(to seconds: Double, generation: Int)
    func setVolume(_ percent: Int)
    /// CLA-168: this engine's service is the active one (true) or not. `ServicePlayer` calls it
    /// at start and on each switch. An engine may then report `.volumeReported`.
    func setActive(_ on: Bool)
    /// CLA-189: myPod quits normally while this engine's service is active. Only the Spotify
    /// engine does something here; the default does nothing.
    func quit()
}

extension Player {
    public func load(trackID: String, context: String?, autoplay: Bool, at: Double?, generation: Int) {
        load(trackID: trackID, context: context, autoplay: autoplay, generation: generation)
        if let at, at > 0 { seek(to: at, generation: generation) }
    }
    public func prepareAtOpen(trackID: String, context: String?, at: Double?) {}
    public func setActive(_ on: Bool) {}
    public func quit() {}
}

/// Card BV (CLA-125): where the newest beta's build number comes from. The app reads one small
/// file on getmypod.app; tests use a fake. It never touches the music services.
public protocol BetaFeed: Sendable {
    /// The newest beta's build number, or nil: offline, no answer in time, or a bad file.
    func latestBuild() async -> Int?
}

/// CLA-128: the activation server. A later PR makes it real; tests use a fake. Each call
/// answers with where the activation stands, `.offline` when the server does not answer.
public protocol Activator: Sendable {
    /// Where does it stand: no mail yet, mail out, or the link clicked? A failure: no usable answer (CLA-180).
    func status() async -> Result<Activation, ConnectionFailure>
    /// Send the mail again, to the same address (card BW, "Send again").
    func sendAgain() async -> Result<Activation, ConnectionFailure>
    /// The page to open, with a new one-time code (getmypod.app/activate/?d=CODE).
    func pageURL() async -> Result<String, ConnectionFailure>
    /// Paid flow, spec D: the join page, with a new one-time code (getmypod.app/join/?d=CODE).
    func joinURL() async -> Result<String, ConnectionFailure>
    /// Paid flow: this Mac signed out of myPod (`/v1/signout`). True when the server took it.
    func signOut() async -> Bool
    /// Paid flow: the "Open myPod" link's key (`/v1/key`). The answer is this Mac's status:
    /// active when the key joined it.
    func claim(_ key: String) async -> Result<Activation, ConnectionFailure>
}

/// How a login ended.
public enum LoginResult: Equatable, Sendable {
    case ok, failed
    /// The login worked, but the account is not Spotify Premium, so it ended (CLA-66). On
    /// Apple Music: there is no subscription (card BM, change 259).
    case notPremium
    /// The user did not allow access to the library (Apple Music, card BM, change 258).
    case denied
}

/// Spotify login and library source (playlists and Liked Songs).
/// It reads each part only when asked, and keeps what it read in memory for the session.
@MainActor
public protocol Library: AnyObject {
    /// The user's playlists in order, with names and track counts but no tracks.
    /// Returns nil when the read fails.
    func playlists() async -> [Playlist]?
    /// The tracks of one playlist, or of Liked Songs for `Playlist.likedSongsID`.
    /// Returns nil when the read fails.
    func tracks(of playlist: String) async -> [Track]?
    /// The playlist list or one playlist's tracks, read again past any cached read.
    /// Returns nil when the read fails.
    func rereadPlaylists() async -> [Playlist]?
    func reread(_ playlist: String) async -> [Track]?
    /// The details of one track ("spotify:track:<id>"). Returns nil when the read fails.
    func track(_ id: String) async -> Track?
    /// CLA-338: the last run's song, for the restore: `[song]` when found, `[]` when it is gone
    /// from `list`, nil when a read failed. The default reads the whole list (as CLA-331 did)
    /// and keeps only that song.
    func resumeSong(_ id: String, in list: String) async -> [Track]?
    /// Reads Liked Songs and the playlist list in the background, at most two reads at a time,
    /// so that a later `playlists()` or `tracks(of:)` can answer at once. CLA-194: answers the
    /// size of what it read, for `app_speed` (no extra read).
    func prefetch() async -> LibraryCount
    /// Logs in through the browser: `.failed` when the user cancels or the login fails.
    /// `page` is nil, or the activate page that the login page then opens in the same tab
    /// (CLA-143, Spotify only).
    func logIn(page: String?) async -> LoginResult
    /// Stops a login that waits for the browser.
    func cancelLogIn() async
    /// Logs in again with the stored login: `.failed` when there is none or it fails.
    func restoreSession() async -> LoginResult
    /// The same, but with `asking` false it never shows an access prompt: a service that would
    /// ask now answers `.failed` (the launch, CLA-202). A library with no prompt has the default.
    func restoreSession(asking: Bool) async -> LoginResult
    /// Forgets the stored login and ends the session.
    func logOut()
    /// CLA-190: the engine's error number of the newest failed read of `key` (a playlist ID,
    /// or "" for the playlist list), for `use_error`. nil when it is not known.
    func failureStatus(of key: String) -> Int?
    /// Called on the main actor while a track read runs: how many of the list's items have
    /// their details, and how many there are. The store sets it.
    var onProgress: (@MainActor (_ playlist: String, _ done: Int, _ total: Int, _ albums: Int) -> Void)? { get set }
    /// The words that name this service's library on screen, such as "Liked Songs".
    var words: LibraryWords { get }
    /// The library's artists, as lists with no tracks: their IDs (`Playlist.isArtistID`) and
    /// names (card BN). `tracks(of:)` reads an artist's songs. nil when the read fails.
    func artists() async -> [Playlist]?
    /// The artists, read again past any cached read (CLA-179, On This Mac). nil when it fails.
    func rereadArtists() async -> [Playlist]?
    /// The iPhone first run: the first `limit` library albums with their covers (`Track.coverID`
    /// form) and keys (name + artist), for the tiles that write "Music" only, and the library's
    /// album count up to `limit`. Read-only. No albums when the read fails.
    func firstRunCovers(limit: Int) async -> FirstRunSmallRead
}

extension Library {
    public var words: LibraryWords { .spotify }
    public func artists() async -> [Playlist]? { [] }
    public func rereadArtists() async -> [Playlist]? { await artists() }
    public func firstRunCovers(limit: Int) async -> FirstRunSmallRead { FirstRunSmallRead() }
    public func failureStatus(of key: String) -> Int? { nil }
    public func restoreSession(asking: Bool) async -> LoginResult { await restoreSession() }
    public func resumeSong(_ id: String, in list: String) async -> [Track]? {
        // Only the saved song, as the contract says (Codex on #919): the Store gives a one-song
        // answer the saved ID, so a list left with one other song must not count as found.
        list.isEmpty ? await track(id).map { [$0] } : await tracks(of: list)?.filter { $0.id == id }
    }
}

/// CLA-194, `app_speed`: how many playlists and songs the start's prefetch read, each nil when
/// its read failed. `songs` counts `LibraryWords.albumsList`: liked songs on Spotify, the
/// library's songs on Apple Music and On This Mac. Hidden lists (`Playlist.isHidden`) do not
/// count, as in `AppState.librarySize`. Counts only.
public struct LibraryCount: Equatable, Sendable {
    public var playlists: Int?, songs: Int?
    public init(playlists: [Playlist]?, songs: [Track]?) {
        self.playlists = playlists.map { $0.filter { !Playlist.isHidden($0.id) }.count }
        self.songs = songs?.count
    }
}

/// The words that name a service's library on screen. The `Library` gives them, so the
/// reducer, the menus and the skins never pick text by service (CLA-103).
public struct LibraryWords: Equatable, Sendable {
    /// The liked list, such as "Liked Songs".
    public var likedSongs: String
    /// The service, as in "Can’t reach Spotify".
    public var service: String
    /// How the user adds a song to the liked list, as in "Like songs in Spotify".
    public var like: String
    /// The screen when the account cannot play: its headline, its line, the row that opens
    /// the plan's page, and the small device's word (card AX screen 135, card BM change 259).
    public var needPlan: String, needPlanLine: String, getPlan: String, noPlan: String
    /// The list that Albums and Cover Flow group into albums: Liked Songs on Spotify, the
    /// songs of the library's albums (`Playlist.libraryID`) on Apple Music, as on an iPod.
    public var albumsList: String
    /// The setup count's noun for `albumsList`'s songs, one and many: "liked song(s)" on
    /// Spotify, "song(s)" on Apple Music, which counts the songs of the library's albums.
    public var oneSong: String, manySongs: String
    /// The main menu has Artists and Songs, and Playlists starts with the liked list, as on an
    /// iPod (card BN). On for Apple Music only.
    public var libraryRows: Bool
    /// CLA-223: Settings has the Songs row, whose All adds the playlists' songs to the Songs list
    /// and Shuffle Songs (`Playlist.allSongsID`). On for Apple Music only.
    public var songsScopeRow: Bool
    /// CLA-220: Cover Flow can show the playlists, with their own covers, and Settings has the
    /// Cover Flow row. On for Apple Music only ("Apple Music first").
    public var coverFlowPlaylists: Bool
    /// CLA-257: a tap on Now Playing's cover opens the playing song's album in Cover Flow. On
    /// for Apple Music only.
    public var coverOpensAlbum: Bool
    /// CLA-259: Settings has the Artists row, whose Popular opens an artist as its popular songs
    /// from the catalog (`AppState.artistList`). On for Apple Music only.
    public var artistShowsRow: Bool

    public init(
        likedSongs: String, service: String, like: String,
        needPlan: String, needPlanLine: String, getPlan: String, noPlan: String,
        albumsList: String = Playlist.likedSongsID, oneSong: String = "liked song", manySongs: String = "liked songs",
        libraryRows: Bool = false, songsScopeRow: Bool = false, coverFlowPlaylists: Bool = false,
        coverOpensAlbum: Bool = false, artistShowsRow: Bool = false
    ) {
        self.likedSongs = likedSongs; self.service = service; self.like = like
        self.needPlan = needPlan; self.needPlanLine = needPlanLine; self.getPlan = getPlan; self.noPlan = noPlan
        self.albumsList = albumsList; self.oneSong = oneSong; self.manySongs = manySongs
        self.libraryRows = libraryRows
        self.songsScopeRow = songsScopeRow
        self.coverFlowPlaylists = coverFlowPlaylists
        self.coverOpensAlbum = coverOpensAlbum
        self.artistShowsRow = artistShowsRow
    }

    public static let spotify = LibraryWords(
        likedSongs: "Liked Songs", service: "Spotify", like: "Like",
        needPlan: "Premium needed", needPlanLine: "To play music, we need Spotify Premium.",
        getPlan: "Get Premium", noPlan: "No Premium")
    public static let appleMusic = LibraryWords(
        likedSongs: "Favorite Songs", service: "Apple Music", like: "Favorite",
        needPlan: "Not subscribed", needPlanLine: "To play music, we need Apple Music.",
        getPlan: "Get Apple Music", noPlan: "No plan",
        albumsList: Playlist.libraryID, oneSong: "song", manySongs: "songs", libraryRows: true, songsScopeRow: true,
        coverFlowPlaylists: true, coverOpensAlbum: true, artistShowsRow: true)
}

/// Holds all app state. Only `send` changes it, and only through `reduce`.
@MainActor @Observable
public final class Store {
    public private(set) var state: AppState
    @ObservationIgnored private let player: any Player
    @ObservationIgnored private let library: any Library
    @ObservationIgnored let env: Dependencies  // internal: the prepared landing copies it (way A, PR 4)
    @ObservationIgnored private var fetches: [Int: Task<Void, Never>] = [:]  // in flight, by token
    /// Counts service switches. A background read with no token that ends after a switch is
    /// dropped, so the old service's lists never show on the new one (CLA-103).
    @ObservationIgnored private(set) var serviceGen = 0
    /// Called after each `.wheel` step that moved something (see `wheelMoved`). The app clicks
    /// and ticks the trackpad here.
    @ObservationIgnored public var onWheelStep: (@MainActor () -> Void)?
    /// CLA-455: the hold switch reached On or Off, once per change. The phone makes one
    /// press tap here and no click (CLA-468); the skin does not click it (`PocketSkin.clicks`).
    @ObservationIgnored public var onHoldChange: (@MainActor () -> Void)?
    /// CLA-306: the running coast's steps (`.flowSteps`), and when the last finger step ticked.
    /// CLA-306: called on each move of the middle cover by a finger or a coast step (no cap),
    /// so the phone starts the cover loads there (`ArtworkLoader.coverFlowMoved`).
    @ObservationIgnored public var onFlowMoved: (@MainActor () -> Void)?
    /// Cover reload loop, plan 2 fix 1 (152 log: "main art now" loads not held): the top screen,
    /// its half look or the main menu's cover sets changed, so the phone refreshes the covers it
    /// holds in the same turn (`ArtworkLoader.coversShifted`), not at the next 250 ms beat.
    @ObservationIgnored public var onCoversShift: (@MainActor () -> Void)?

    /// Plan 2 fix 1: the change after which the covers to hold are not the same.
    nonisolated static func coversShift(from before: AppState, to after: AppState) -> Bool {
        // Each part is cheap: an enum compare, and two arrays of at most `mainArtCount` tracks.
        // Plan 3 PR 3: and the playing song, whose covers Now Playing asks at once (the phone's
        // loader starts a view's load only for a cover in use).
        before.top.screen != after.top.screen || before.mainArt != after.mainArt || before.nextArt != after.nextArt
            || before.current != after.current
            // CLA-402: the album screen's middle album, and the screen itself showing or not.
            || before.inner.middle != after.inner.middle || before.innerLook != after.innerLook
    }
    /// CLA-306: a cover that a finger or a coast brings to the middle, at most once per
    /// `flowTickGap`. The phone clicks and taps here, once per cover (Jason 12:08 JST 12-15);
    /// the finger's moves themselves never click. `onWheelStep` stays the wheel's own step.
    @ObservationIgnored public var onFlowTick: (@MainActor () -> Void)?
    @ObservationIgnored var flowStepper: Task<Void, Never>?
    @ObservationIgnored let letterEnd = LetterEnd()  // #1491: the big letter's exact end on the iPhone
    /// #1240: the album screen strip's glide after a lift, one click and tap per album that it
    /// brings to the middle (`innerSteps`); a new finger action or another glide ends it.
    @ObservationIgnored var innerTicker: Task<Void, Never>?
    @ObservationIgnored private var lastFlowTick = -Double.infinity
    /// CLA-306: finger steps tick at most once in this many seconds; a long flick passes more
    /// covers than that, and the extra ones are silent.
    static let flowTickGap = 0.025
    /// CLA-230: the play log. Off unless the app starts it (the iPhone does); tests give their own.
    @ObservationIgnored public var playLog = PlayLog.shared
    /// CLA-334: the main menu cover sets' play log lines.
    @ObservationIgnored var artLog = MainArtLog()
    /// CLA-381 (log only): one line per library change reread.
    @ObservationIgnored var rereadLog = LibraryRereadLog()
    /// CLA-399 (log only): the half screens' cover times (`HalfCoverClock`). Tests give their own.
    @ObservationIgnored var halfCovers = HalfCoverClock.shared
    /// CLA-336: the play log line per Cover Flow finger gesture.
    @ObservationIgnored var flowLog = FlowGestureLog()
    @ObservationIgnored private var listTurnLog = ListTurnLog()  // #1491
    /// Way A, PR 4: every write of `state` (each send, the library writer) and the case names of
    /// the last ones, so a prepared landing knows whether the state moved since its copy.
    @ObservationIgnored var writes = 0
    @ObservationIgnored var lastWrites = [String](repeating: "", count: Store.writesKept)
    /// Tests (way A, PR 5): runs after each try's copy is made, with the try number from 1.
    @ObservationIgnored var afterPrepare: (@MainActor (Action, Int) -> Void)?
    /// Way A, PR 5: the last prepared send in line; the next one waits for it.
    @ObservationIgnored var lastLanding: Task<Void, Never>?

    /// CLA-336: the phone asked the Taptic Engine for a flow step's tap (in `onFlowTick`), for
    /// the play log's "taps" count.
    public func flowTapped() { flowLog.tapped() }
    /// #809: adds the playing song to the library. Only the iPhone sets it; nil on the Mac,
    /// where the library stays read-only. With none, the center does not hold
    /// (`AppState.hasLibraryWriter`), and an add that still comes ends as `.failed`.
    @ObservationIgnored public var libraryWriter: (any LibraryWriter)? {
        didSet { wrote("libraryWriter"); state.hasLibraryWriter = libraryWriter != nil }
    }
    /// Opens the Spotify app's download page in the browser (card BB). The app sets it.
    @ObservationIgnored public var onGetSpotifyApp: (@MainActor () -> Void)?
    /// Opens Spotify's Premium page in the browser (card AX, screen 135). The app sets it.
    @ObservationIgnored public var onGetPremium: (@MainActor () -> Void)?
    /// Covers flow: the iPhone loads these covers to its disk cache and returns when all are in
    /// or failed (`Effect.firstRunMenuCovers`). nil (the Mac, tests): they count as in at once.
    @ObservationIgnored public var onPrefetchCovers: (@MainActor @Sendable ([String]) async -> Void)?
    /// Opens the Mac's privacy settings for Apple Music (card BM, change 258). The app sets it.
    @ObservationIgnored public var onOpenPrivacy: (@MainActor () -> Void)?
    /// Card CX: About's Report a Problem. The phone app sets it to share the play log (CLA-230);
    /// the Mac App Store version opens a new mail to feedback@getmypod.app.
    @ObservationIgnored public var onOpenMail: (@MainActor () -> Void)?
    /// #1170: opens a URL on the phone and answers whether it opened (`UIApplication.open`).
    @ObservationIgnored public var onOpenURL: (@MainActor (String, @escaping @MainActor (Bool) -> Void) -> Void)?
    /// The Mac App Store version: buy the unlock with StoreKit, or restore it. The app answers
    /// with `.purchaseEnded(flow:)` for this flow number.
    @ObservationIgnored public var onBuyApp: (@MainActor (_ flow: Int) -> Void)?
    @ObservationIgnored public var onRestoreApp: (@MainActor (_ flow: Int) -> Void)?
    /// Makes `service` the active one in the player and the library, before any later effect
    /// runs (CLA-103). The app sets it. Then the state gets the library's words.
    @ObservationIgnored public var onSetService: (@MainActor (MusicService) -> Void)?
    /// Opens the beta download page, and quits the app (card BI v2). The app sets them.
    @ObservationIgnored public var onGetNewBeta: (@MainActor () -> Void)?
    @ObservationIgnored public var onQuit: (@MainActor () -> Void)?
    /// Card AN.1 (CLA-43): fade the device window in or out. The app sets them.
    @ObservationIgnored public var onShowWindow: (@MainActor () -> Void)?
    @ObservationIgnored public var onHideWindow: (@MainActor () -> Void)?
    /// CLA-97: the beta analytics sender. The app sets it (A3); nil sends nothing.
    @ObservationIgnored public var onBetaEvent: (@MainActor (BetaEvent) -> Void)?
    /// Card BW: opens the activator's page URL (getmypod.app/activate/?d=CODE) in the browser. The app sets it.
    @ObservationIgnored public var onOpenActivatePage: (@MainActor (String) -> Void)?
    /// CLA-203: the last 2 minutes of facts, in memory only, for the problem events.
    @ObservationIgnored public let timeline = Timeline()
    /// CLA-206: when each event with a timeline (`problem_after` too) went out in the last hour,
    /// and CLA-203: the `song_cut` events of this launch. Caps for launch scale: at most
    /// `timelineCap` in any rolling hour, at most `cutCap` cuts per launch.
    @ObservationIgnored private var timelineTimes: [Double] = []
    @ObservationIgnored private var cutsSent = 0
    static let timelineCap = 10, timelineWindow = 3600.0, cutCap = 3

    /// CLA-206: an event with a timeline can go out at `now`: fewer than `timelineCap` went out
    /// in the hour before it.
    private func timelineRoom(at now: Double) -> Bool {
        timelineTimes.removeAll { now - $0 >= Self.timelineWindow }
        return timelineTimes.count < Self.timelineCap
    }
    /// CLA-203: the problem that waits for its `problem_after`: its name, when it came, whether
    /// control came back since. One at a time.
    @ObservationIgnored private var after: (problem: String, at: Double, back: Bool, service: MusicService)?
    /// Where the settings are saved. When set, `init` loads them into the state.
    @ObservationIgnored private let settingsStore: (any SettingsStore)?
    /// CLA-331: the last spot written to (or loaded from) `settingsStore`.
    @ObservationIgnored private var resumeWritten: ResumeSpot?
    /// Card BV: the launch check's source. With none, the check finds nothing.
    @ObservationIgnored private let betaFeed: (any BetaFeed)?
    /// CLA-128: the activation server. With none, the requests get no answer.
    @ObservationIgnored private let activator: (any Activator)?

    public init(
        player: any Player, library: any Library, state: AppState = AppState(), env: Dependencies = .live,
        settings: (any SettingsStore)? = nil, betaFeed: (any BetaFeed)? = nil, activator: (any Activator)? = nil,
        platform: Platform = .mac
    ) {
        self.player = player; self.library = library; self.state = state; self.env = env
        settingsStore = settings
        self.betaFeed = betaFeed
        self.activator = activator
        self.state.platform = platform  // CLA-202
        self.state.hasLibraryWriter = false  // #809: none until the app sets `libraryWriter`
        self.state.words = library.words
        library.onProgress = { [weak self] playlist, done, total, albums in
            self?.send(.readProgress(playlist, done: done, total: total, albums: albums))
        }
        if let settings {
            self.state.settings = Settings(from: settings)
            Settings.dropOldLook(in: settings, self.state.features)
            resumeWritten = ResumeSpot(from: settings)
            // The player keeps its own shuffle and repeat for when it takes over playback later.
            player.setShuffle(self.state.shuffle)
            player.setRepeat(self.state.repeatMode)
        }
        // CLA-202: a saved service that this platform does not have reads as its first one.
        if !self.state.features.services.contains(self.state.service) { self.state.service = self.state.features.services[0] }
        // CLA-331: the last run's song, shown paused once its list is read (`resumeStep`).
        if let settings, let spot = ResumeSpot(from: settings) {
            if spot.service == self.state.service, spot.canPlayBack {
                self.state.resumeWaiting = spot
            } else {  // another service's spot, or one Spotify cannot load, would never show: it goes (CTO on #895)
                ResumeSpot.save(nil, to: settings); resumeWritten = nil
            }
        }
    }

    /// CLA-203: sends an event; a problem gets the 2 minutes before it, within the caps, and
    /// starts its `problem_after`. Over the cap a problem goes out as before, with no timeline;
    /// a `song_cut` over its cap does not go out.
    func track(_ event: BetaEvent, before: AppState, at now: Double, stateSeconds: Int? = nil) {
        guard event.isProblem else { onBetaEvent?(event); return }
        if case .songCut = event {
            guard cutsSent < Self.cutCap else { return }
            cutsSent += 1
        }
        guard timelineRoom(at: now) else { onBetaEvent?(event); return }
        timelineTimes.append(now)
        var pos: Int?, len: Int?
        if let current = before.current {
            pos = Int(before.t.rounded(.down))
            if let length = before.track(current)?.duration, length > 0 { len = Int(length.rounded()) }
        }
        let context = ProblemContext(timeline: timeline.text(at: now), pos: pos, len: len,
                                     playing: before.isPlaying, screen: before.top.screen.eventName,
                                     stateSeconds: stateSeconds)
        onBetaEvent?(.problem(event, context))
        if after == nil, timelineRoom(at: now) {  // its `problem_after` needs a place under the cap
            timelineTimes.append(now)
            after = (event.problemName, now, false, before.service)  // the problem's service (Codex on #529)
            timeline.holdFrom = now
            // A problem made while myPod quits gets its `problem_after` at once (Codex on #529).
            if state.quitting { finishAfter(at: now, quit: true); return }
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(Timeline.span))
                guard let self else { return }
                self.finishAfter(at: self.env.now(), quit: false)
            }
        }
    }

    /// CLA-203: `problem_after` for the waiting problem, 2 minutes after it or at the quit.
    private func finishAfter(at now: Double, quit: Bool) {
        guard let after, quit || now - after.at >= Timeline.span else { return }
        self.after = nil
        let text = timeline.text(since: after.at, at: now)  // before the hold ends
        timeline.holdFrom = nil
        onBetaEvent?(.problemAfter(problem: after.problem, timeline: text, quit: quit,
                                   back: after.back, playing: state.isPlaying, service: after.service))
    }

    /// Waits for in-flight library fetches to deliver their results. For tests.
    func settle() async {
        while let task = fetches.values.first { await task.value }
    }

    /// An activation server answer as an action. No usable answer is `.offline`, with why (CLA-180).
    private static func answer(_ answer: Result<Activation, ConnectionFailure>, request: Int?) -> Action {
        switch answer {
        case .success(let activation): .activation(activation, request: request)
        case .failure(let failure): .activation(.offline, request: request, failure: failure)
        }
    }

    /// CLA-128: at launch, the stored activation of this Mac. The answer comes
    /// with no request number, so it is dropped here when a newer request started meanwhile.
    public func checkActivationAtLaunch() {
        guard let activator, state.features.activation else { return }  // CLA-202: no activation on the phone
        let request = state.activateRequest
        Task { [weak self] in
            let answer = await activator.status()
            guard let self, self.state.activateRequest == request else { return }
            self.send(Store.answer(answer, request: nil))
        }
    }

    /// A browser login. CLA-143: `activating` asks for the activate page first, for at most
    /// `pageWait` seconds. On time, the login page takes the tab on to it; late, no answer or
    /// an error, the login goes on without it, as before.
    private func logIn(_ token: Int, activating: Bool) {
        let library = self.library, activator = activating ? self.activator : nil
        Task { [weak self] in
            var page: String?
            if let activator {
                page = await Self.within(Self.pageWait) { try? await activator.pageURL().get() }  // a failure: the login goes on
                // MENU, Cancel or a newer login came while it waited: this login must not start
                // (Codex on #330).
                guard let state = self?.state, state.top.screen == .auth, state.top.token == token else { return }
                if page != nil { self?.send(.loginCarriesActivate(token: token)) }
            }
            guard let self else { return }
            let result = self.passing(await library.logIn(page: page), token: token)
            switch result {
            case .notPremium: self.send(.notPremium(token: token))
            case .denied: self.send(.accessDenied(token: token))
            case .ok, .failed: self.send(.authDone(token: token, ok: result == .ok))
            }
        }
    }
    static let pageWait = 2.0

    /// CLA-253 (decided by Jason 17:02 JST 12-13): where `Features.noSubscriptionLogin` is on, an Apple Music login with no
    /// subscription counts as a login that worked, and the play log says so.
    /// CLA-259: it also says whether the account plays catalog songs, for the attempt `token`,
    /// before that attempt's result, so the reducer drops it with a late attempt's (Codex on #770).
    func passing(_ result: LoginResult, token: Int) -> LoginResult {
        guard Self.passes(result, state) else {
            if result == .ok { send(.catalogPlays(true, token: token)) }
            return result
        }
        send(.catalogPlays(false, token: token))  // no Artists row, artists open as My songs
        playLog.add("sign in: no Apple Music subscription, signs in for its own songs (CLA-253)")
        return .ok
    }

    nonisolated static func passes(_ result: LoginResult, _ state: AppState) -> Bool {
        result == .notPremium && state.features.noSubscriptionLogin && state.service == .appleMusic
    }

    /// The answer of `work`, or nil when it takes longer than `seconds`.
    static func within(_ seconds: Double, _ work: @escaping @Sendable () async -> String?) async -> String? {
        await withTaskGroup(of: String?.self) { group in
            group.addTask { await work() }
            group.addTask { try? await Task.sleep(for: .seconds(seconds)); return nil }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    /// CLA-338: the restore's one song under the saved ID.
    nonisolated static func keyed(_ track: Track, as id: String) -> Track {
        var track = track
        track.id = id
        return track
    }

    /// CLA-306: a finger action moved Cover Flow's middle cover (the panel did not open).
    /// CLA-370: the play log line of a thumb's follow that ended with this action (its glide came
    /// to rest, another input or screen ended it, or a new turn started during its glide).
    nonisolated static func wheelFollowLine(from old: AppState, to new: AppState, now: Double) -> String? {
        guard let ended = old.wheelFollow, new.wheelFollow?.log.startedAt != ended.log.startedAt else { return nil }
        return ended.line(now: now)
    }

    nonisolated static func flowMoved(from old: AppState, to new: AppState) -> Bool {
        old.top.screen == .coverFlow && new.top.screen == .coverFlow && old.stack.count == new.stack.count
            && old.top.sel != new.top.sel
    }

    /// CLA-306: the click and tap of a cover that came to the middle, at most once per
    /// `flowTickGap`. True when it ticked.
    private func flowTick(at now: Double) -> Bool {
        guard now - lastFlowTick >= Self.flowTickGap else { return false }
        lastFlowTick = now
        onFlowTick?()
        return true
    }

    /// #1240: the album that sits in the middle of the strip at `place` (the ends' give stays
    /// on the first or last album).
    nonisolated static func innerSlot(_ place: Double, count: Int) -> Int {
        Int(min(max(place, 0), Double(max(count - 1, 0))).rounded())
    }

    /// #1240: the times (seconds from `now`) at which `state`'s glide brings another album to
    /// the middle, until it rests (at most 5 s), and how many albums each time.
    nonisolated static func innerSteps(_ state: AppState, now: Double) -> [(time: Double, albums: Int)] {
        guard let glide = state.inner.glide else { return [] }
        let count = state.coverFlowAlbums.count
        var steps: [(time: Double, albums: Int)] = []
        var slot = innerSlot(state.innerPlace(at: now), count: count), t = now
        while !glide.rests(at: t) && t < now + 5 {
            t += 1.0 / 120
            let next = innerSlot(state.innerPlace(at: t), count: count)
            if next != slot { steps.append((t - now, abs(next - slot))); slot = next }
        }
        return steps
    }

    /// #1240 (Designer 2's call, as the front's Cover Flow): a finger action on the album
    /// screen's strip. A drag that brings another album to the middle ticks now (a click and a
    /// tap, `onFlowTick`); a lift's glide ticks at each album it brings there; a tap on a side
    /// cover ticks once (the skin does not click it: `PocketSkin.clicksOnInput`). Nothing else
    /// that moves the strip ticks. Each finger action ends the last glide's ticks.
    private func innerFlowSound(_ action: Action, from before: AppState, now: Double) {
        guard before.innerLook == .albums, state.innerLook == .albums else { return }
        if state.inner.glide != before.inner.glide || state.inner.drag != nil { innerTicker?.cancel(); innerTicker = nil }
        let count = state.coverFlowAlbums.count
        switch action {
        case .flowDrag:
            guard Self.innerSlot(before.innerPlace(at: now), count: count) != Self.innerSlot(state.innerPlace(at: now), count: count) else { return }
            onFlowMoved?()
            _ = flowTick(at: now)
        case .flowLift:
            guard let glide = state.inner.glide, glide != before.inner.glide else { return }
            let steps = Self.innerSteps(state, now: now), sleep = env.sleep
            guard !steps.isEmpty else { return }
            innerTicker = Task { [weak self] in
                var waited = 0.0
                for step in steps {
                    await sleep(max(0, step.time - waited))
                    waited = max(waited, step.time)
                    guard !Task.isCancelled, let self, self.state.inner.glide == glide, self.state.innerShows else { return }
                    self.onFlowMoved?()
                    _ = self.flowTick(at: self.env.now())
                }
            }
        case .flowTap(let index):
            // The same compare as the reducer's and the skin's: not the album in the middle now.
            guard index != before.innerMiddle(at: now), !state.inner.open, state.inner.glide != before.inner.glide else { return }
            onFlowMoved?()
            _ = flowTick(at: now)
        default: break
        }
    }

    /// CLA-306: sends `.flowStep` at each of `times` (seconds from now), one per crossing, and
    /// stops as soon as that coast no longer runs (a finger, another input, its end).
    private func stepFlow(token: Int, times: [Double]) {
        flowStepper?.cancel()
        let sleep = env.sleep
        flowStepper = Task { [weak self] in
            var waited = 0.0
            for (i, time) in times.enumerated() {
                await sleep(max(0, time - waited))
                waited = max(waited, time)
                guard !Task.isCancelled, let self, case .coast(_, _, let running)? = self.state.flowGesture, running == token else { return }
                self.send(.flowStep(token: token, last: i == times.count - 1))
            }
        }
    }

    /// CLA-331: writes the song on screen and its place, in this `send`, so a kill or an update
    /// right after a quit or the app leaving the front finds it saved.
    private func saveResumeSpot(_ action: Action, from before: AppState, to store: any SettingsStore) {
        var now = action == .appInactive
        if case .willQuit = action { now = true }
        switch ResumeSpot.write(before: before.resumeSpot, after: state.resumeSpot, written: resumeWritten,
                                playing: state.isPlaying, now: now) {
        case .spot(let spot)?: ResumeSpot.save(spot, to: store); resumeWritten = spot
        case .remove?: ResumeSpot.save(nil, to: store); resumeWritten = nil
        case nil: break
        }
        // CLA-331 (CTO on #895): the last run's spot left with no song on screen that is kept
        // (its song is gone, another service is on, or Spotify took over a song with no list,
        // Codex on #901): it is removed, so it does not come back at the next start.
        if before.resumeWaiting != nil, state.resumeWaiting == nil, state.resumeSpot == nil, resumeWritten != nil {
            ResumeSpot.save(nil, to: store); resumeWritten = nil
        }
    }

    /// The action's case name only, never its values (a song list can be long).
    nonisolated static func caseName(_ action: Action) -> String {
        Mirror(reflecting: action).children.first?.label ?? "\(action)"
    }

    public func send(_ action: Action) { send(action, prepared: nil) }

    func send(_ action: Action, prepared: Prepared?) {
        // First-run freezes (log only): the reducer and the store's own steps, while the first run
        // moves on the phone; off it only sends.
        // Read steps (log only): a library read's result is timed: "read applied: <case> 7.2 ms"
        // (from `ListBuilds.logFrom` ms).
        let timed = ListBuilds.isReadResult(action) && playLog.isOn
        let start = ContinuousClock.now
        MainWork.shared.measure(MainWork.send(action)) { sendNow(action, prepared: prepared) }
        let ms = timed ? ReadSteps.ms(ContinuousClock.now - start) : 0
        if ms >= ListBuilds.logFrom { playLog.add("read applied: \(Self.caseName(action)) \(ReadSteps.text(ms)) ms") }
    }

    private func sendNow(_ action: Action, prepared: Prepared?) {
        wrote(playLog.isOn ? Self.caseName(action) : "")
        let before = state
        let effects: [Effect]
        if let prepared {  // way A, PR 4: the same reduce, done on a copy off the main thread
            state = prepared.state
            effects = prepared.effects
        } else {
            effects = reduce(&state, action, InputAge.seconds > 0 ? inputEnv() : env)
        }
        afterReduce(action, before: before, effects: effects)
    }

    /// CLA-414: the store's clock at the time the finger made this input (`InputAge`).
    @inline(never) private func inputEnv() -> Dependencies {
        let made = env.now() - InputAge.seconds
        var env = env
        env.now = { made }
        return env
    }

    /// What follows the reducer: the log, the timeline, the saves, the sounds and the effects. In its
    /// own function, so `reduce` does not pay for its debug stack frame (reducer stack limit).
    @inline(never) private func afterReduce(_ action: Action, before: AppState, effects: [Effect]) {
        // CLA-393: a progress report that changed nothing is not a write, so a copy being
        // prepared stays good (the library reports at the end of every list read).
        if Self.changedNothing(action, from: before, to: state, effects: effects) { unwrote() }
        let now = env.now() - InputAge.seconds
        // How long the state before this action held: read before the action changes it.
        let stateSeconds = timeline.stateSeconds(at: now)
        timeline.record(action, from: before, to: state, at: now)
        marksSavesAndSounds(action, from: before, now: now)
        logPlay(action, from: before, effects: effects, now: now)
        if before.letterUntil != state.letterUntil { letterEnd.follow(self) }
        for effect in effects { runEffect(effect, for: action, before: before, now: now, stateSeconds: stateSeconds) }
    }

    /// The steps before the effects run, in this order: the control and finish marks, the settings
    /// and resume saves, the wheel and Cover Flow sounds, and their log lines.
    private func marksSavesAndSounds(_ action: Action, from before: AppState, now: Double) {
        // Only a real return of control: the reducer ignores `.controlBack` with no loss open (Codex on #529).
        if case .controlBack = action, before.controlLostAt != nil { after?.back = true }
        if case .willQuit = action { finishAfter(at: now, quit: true) } else { finishAfter(at: now, quit: false) }
        if let settingsStore, state.settings != before.settings { state.settings.save(to: settingsStore) }
        if let settingsStore { saveResumeSpot(action, from: before, to: settingsStore) }
        if case .wheel = action, wheelMoved(from: before, to: state) { onWheelStep?() }
        if before.hold != state.hold { onHoldChange?() }  // CLA-455
        if Self.coversShift(from: before, to: state) { onCoversShift?() }  // plan 2 fix 1
        // CLA-370: the thumb's follow brought another cover to the middle: the wheel's own click
        // and tap, once per change, and the cover loads start there (as a finger's step).
        if case .wheelFollow = action, wheelMoved(from: before, to: state) { onWheelStep?(); onFlowMoved?() }
        if playLog.isOn, let line = Self.wheelFollowLine(from: before, to: state, now: now) { playLog.add(line) }
        // CLA-306: a cover that the finger or a coast brings to the middle taps (no click sound).
        var flowMoved = false, flowTicked = false
        if action.isFlow, Self.flowMoved(from: before, to: state) {
            flowMoved = true
            onFlowMoved?()
            flowTicked = flowTick(at: now)
        }
        // #1240: the album screen's strip, as Cover Flow's finger (`innerFlowSound`).
        if action.isFlow, state.innerShows { innerFlowSound(action, from: before, now: now) }
        if playLog.isOn {  // #1491: the wheel's steps in Artists, Albums and Songs
            for line in listTurnLog.record(action, from: before, to: state, moved: wheelMoved(from: before, to: state), now: now) {
                playLog.add(line)
            }
        }
        if playLog.isOn {  // CLA-336: the line per Cover Flow finger gesture
            for line in flowLog.record(action, from: before, to: state, moved: flowMoved, ticked: flowTicked, now: now) {
                playLog.add(line)
            }
        }
    }

    /// Runs one effect of `action`. `before`, `now` and `stateSeconds` are `afterReduce`'s, for the
    /// log lines and the analytics event.
    private func runEffect(_ effect: Effect, for action: Action, before: AppState, now: Double, stateSeconds: Int?) {
        switch effect {
        case .load(let id, let context, let autoplay, let gen):
            player.load(trackID: id, context: context, autoplay: autoplay, generation: gen)
        case .loadAt(let id, let context, let at, let gen):  // CLA-331
            player.load(trackID: id, context: context, autoplay: true, at: at, generation: gen)
        case .prepareAtOpen(let id, let context, let at): player.prepareAtOpen(trackID: id, context: context, at: at)
        case .pause: player.pause()
        case .resume: player.resume()
        case .stop: player.stop()
        case .quitPlayer: player.quit()
        case .next(let gen): player.next(generation: gen)
        case .prev(let gen): player.prev(generation: gen)
        case .setShuffle(let on): player.setShuffle(on)
        case .setRepeat(let mode): player.setRepeat(mode)
        case .seek(let t, let gen): player.seek(to: t, generation: gen)
        case .setVolume(let v): player.setVolume(v)
        // A stale token is ignored by the reducer.
        case .fetchPlaylists(let token): fetchPlaylists(token: token, for: action)
        case .fetchArtists(let token): fetchArtists(token: token, for: action)
        case .fetchTracks(let token, let id): fetchTracks(token: token, of: id, for: action)
        case .refreshPlaylists: refreshPlaylists(for: action)
        case .refreshTracks(let id): refreshTracks(id, for: action)
        case .refreshArtists: refreshArtists(for: action)
        case .readArtTracks(let token, let id): readArtTracks(token: token, of: id, for: action)
        case .readResumeSong(let list, let id): readResumeSong(id, in: list)
        case .readTrack(let id):
            let (library, gen) = (self.library, serviceGen)
            Task { [weak self] in
                let track = await library.track(id)
                guard let self, self.serviceGen == gen else { return }
                self.send(.trackRead(id, track))
            }
        case .addToLibrary(let id):
            let (writer, gen) = (libraryWriter, serviceGen)
            Task { [weak self] in
                // CLA-320: the writer's start comes before its end, from the same task.
                let result = await writer?.add(id, willAdd: { [weak self] in
                    guard let self, self.serviceGen == gen else { return }
                    self.send(.libraryAddStarted(track: id))
                }) ?? .failed
                guard let self, self.serviceGen == gen else { return }  // the service changed
                self.send(.libraryAddEnded(result, track: id))
            }
        case .prefetch:
            playLog.add("prefetch, from \(Self.caseName(action))")  // CLA-235
            let library = self.library, gen = serviceGen
            Task(priority: .utility) { [weak self] in
                let count = await library.prefetch()
                guard let self, self.serviceGen == gen else { return }  // another service's count
                self.send(.libraryCounted(count))
            }
        case .firstRunCovers(let limit):
            let library = self.library, gen = serviceGen
            Task(priority: .userInitiated) { [weak self] in
                let started = ContinuousClock.now
                let read = await library.firstRunCovers(limit: limit)
                guard let self, self.serviceGen == gen else { return }  // another service's covers
                self.playLog.add("first run: covers \(read.albums.count) of \(read.libraryAlbums) albums at \(PlayLog.ms(since: started)) ms")
                self.send(.firstRunCovers(read.albums, albums: read.libraryAlbums))
            }
        case .firstRunMenuCovers(let covers):
            let prefetch = onPrefetchCovers, gen = serviceGen
            Task(priority: .userInitiated) { [weak self] in
                let started = ContinuousClock.now
                await prefetch?(covers)
                guard let self, self.serviceGen == gen else { return }  // another service's covers
                self.playLog.add("first run: menu covers \(covers.count) in at \(PlayLog.ms(since: started)) ms")
                self.send(.firstRunMenuCoversLoaded)
            }
        case .logIn(let token): logIn(token, activating: false)
        case .logInActivating(let token): logIn(token, activating: true)
        case .getSpotifyApp: onGetSpotifyApp?()
        case .getPremium: onGetPremium?()
        case .openPrivacy: onOpenPrivacy?()
        case .flowSteps(let token, let times): stepFlow(token: token, times: times)
        case .openMail: onOpenMail?()
        case .openMusicApp: openMusicApp()
        case .buyApp(let flow): onBuyApp?(flow)
        case .restoreApp(let flow): onRestoreApp?(flow)
        case .getNewBeta: onGetNewBeta?()
        case .quit: onQuit?()
        case .showWindow: onShowWindow?()
        case .hideWindow: onHideWindow?()
        case .track(let event): track(event, before: before, at: now, stateSeconds: stateSeconds)
        case .openActivatePage(let request):
            guard let activator else { break }
            let flow = state.activateFlow
            Task { [weak self] in
                let url = await activator.pageURL()
                guard let self, self.state.activateFlow == flow else { return }  // Cancel or MENU came first
                switch url {
                case .success(let url): self.onOpenActivatePage?(url)
                case .failure(let failure): self.send(.activation(.offline, request: request, failure: failure))
                }
            }
        case .openJoinPage(let flow, let signIn):
            guard let activator else { break }
            Task { [weak self] in
                let url = await activator.joinURL()
                guard let self, self.state.payFlow == flow else { return }  // Cancel or MENU came first
                switch url {
                case .success(let url): self.onOpenActivatePage?(signIn ? OpenLink.signInPage(url) : url)
                case .failure: self.send(.joinFailed(flow: flow))
                }
            }
        case .signOutOfMyPod:
            guard let activator else { break }
            Task { [weak self] in
                let ok = await activator.signOut()
                self?.send(.signedOutOfMyPod(ok: ok))
            }
        case .sendActivationAgain(let request):
            guard let activator else { break }
            Task { [weak self] in
                let answer = await activator.sendAgain()
                self?.send(Store.answer(answer, request: request))
            }
        case .checkActivation(let request):
            guard let activator else { break }
            Task { [weak self] in
                let answer = await activator.status()
                self?.send(Store.answer(answer, request: request))
            }
        case .claimKey(let key, let request):
            guard let activator else { break }
            Task { [weak self] in
                let answer = await activator.claim(key)
                self?.send(Store.answer(answer, request: request))
            }
        case .checkLatestBeta:
            guard let betaFeed else { break }
            Task { [weak self] in  // the read runs off the main actor; only its answer comes back
                guard let build = await betaFeed.latestBuild() else { return }
                self?.send(.latestBeta(build))
            }
        case .cancelLogIn:
            let library = self.library
            Task { await library.cancelLogIn() }
        case .restoreSession(let token, let ask):
            let library = self.library
            Task { [weak self] in
                guard let self else { return }
                let result = self.passing(await library.restoreSession(asking: ask), token: token)
                switch result {
                case .notPremium: self.send(.notPremium(token: token))
                case .denied: self.send(.accessDenied(token: token))
                case .ok, .failed: self.send(.restored(token: token, ok: result == .ok))
                }
            }
        case .logOut: library.logOut()
        case .setService(let service):
            serviceGen += 1
            onSetService?(service)
            send(.libraryWords(library.words))
        }
    }
}

/// The library reads of `runEffect`, one method each.
extension Store {
    private func fetchPlaylists(token: Int, for action: Action) {
        let (library, log, cause) = (self.library, playLog, Self.caseName(action))
        fetches[token] = Task { [weak self] in
            let started = ContinuousClock.now
            log.add("read playlists start, from \(cause)")
            let result = await library.playlists()
            log.add("read playlists end \(PlayLog.ms(since: started)) ms " + (result.map { "\($0.count)" } ?? "failed"))
            self?.fetches[token] = nil
            if result == nil { self?.send(.readFailed(token: token, status: library.failureStatus(of: ""))) }
            await self?.sendPrepared(.playlistsLoaded(token: token, playlists: result))
        }
    }

    private func fetchArtists(token: Int, for action: Action) {
        let (library, log) = (self.library, playLog)
        log.add("read artists start, from \(Self.caseName(action))")
        fetches[token] = Task { [weak self] in
            let started = ContinuousClock.now
            let result = await library.artists()
            log.add("read artists \(PlayLog.ms(since: started)) ms " + (result.map { "\($0.count)" } ?? "failed"))
            self?.fetches[token] = nil
            if result == nil { self?.send(.readFailed(token: token, status: library.failureStatus(of: AppState.artistsKey))) }
            await self?.sendPrepared(.artistsLoaded(token: token, artists: result))
        }
    }

    private func fetchTracks(token: Int, of id: String, for action: Action) {
        let (library, log, cause) = (self.library, playLog, Self.caseName(action))
        fetches[token] = Task { [weak self] in
            let started = ContinuousClock.now
            log.add("read list \(Playlist.logName(id)) start, from \(cause)")
            let result = await library.tracks(of: id)
            log.add("read list \(Playlist.logName(id)) end \(PlayLog.ms(since: started)) ms " + (result.map { "\($0.count)" } ?? "failed"))
            self?.fetches[token] = nil
            if result == nil { self?.send(.readFailed(token: token, status: library.failureStatus(of: id))) }
            await self?.sendPrepared(.tracksLoaded(token: token, playlist: id, tracks: result))
        }
    }

    private func refreshPlaylists(for action: Action) {
        // CLA-235: which action asks for a quiet reread of the playlist list (a start
        // read it twice, and once more about a minute later).
        playLog.add("playlists reread, from \(Self.caseName(action))")
        let (library, gen) = (self.library, serviceGen)
        Task(priority: .utility) { [weak self] in
            let result = await library.rereadPlaylists()
            guard let self, self.serviceGen == gen else { return }
            await self.sendPrepared(.playlistsRefreshed(result)) { [weak self] in self?.serviceGen == gen }
        }
    }

    private func refreshTracks(_ id: String, for action: Action) {
        playLog.add("list \(Self.listName(id)) reread, from \(Self.caseName(action))")  // CLA-235, CLA-401: no IDs
        let (library, gen) = (self.library, serviceGen)
        Task(priority: .utility) { [weak self] in
            let result = await library.reread(id)
            guard let self, self.serviceGen == gen else { return }
            await self.sendPrepared(.tracksRefreshed(playlist: id, tracks: result)) { [weak self] in self?.serviceGen == gen }
        }
    }

    private func refreshArtists(for action: Action) {
        playLog.add("artists reread, from \(Self.caseName(action))")  // CLA-235
        let (library, gen) = (self.library, serviceGen)
        Task(priority: .utility) { [weak self] in
            let result = await library.rereadArtists()
            guard let self, self.serviceGen == gen else { return }
            self.send(.artistsRefreshed(result))
        }
    }

    private func readArtTracks(token: Int, of id: String, for action: Action) {
        playLog.add("quiet read \(Self.listName(id)), from \(Self.caseName(action))")  // CLA-235, CLA-401: no IDs
        let library = self.library
        Task(priority: .utility) { [weak self] in
            let result = await library.tracks(of: id)
            await self?.sendPrepared(.artTracksRead(token: token, playlist: id, tracks: result))
        }
    }

    /// CLA-331
    private func readResumeSong(_ id: String, in list: String) {
        let (library, gen) = (self.library, serviceGen)
        Task { [weak self] in
            var tracks = await library.resumeSong(id, in: list)  // CLA-338: the one song, not its whole list
            // CLA-338 (build 101): a one-song answer is the saved song, even under another
            // ID (after a hold-Center add, the library copy answers under its library ID).
            // It keeps the saved ID, so Play loads it as before the add.
            if let only = tracks, only.count == 1, only[0].id != id { tracks = [Self.keyed(only[0], as: id)] }
            guard let self, self.serviceGen == gen else { return }  // another service's read
            self.send(.resumeRead(list: list, track: id, tracks: tracks))
        }
    }
}

extension Store {
    /// #1170: the Apple Music app, and the App Store page (Jason 01:21 JST 12-23)
    static let musicAppURL = "music://", musicStoreURL = "https://apps.apple.com/app/apple-music/id1108187390"

    /// "Open Apple Music": the Music app; when it is not on the phone (the open answers false),
    /// its App Store page, so the person can get it back. One log line, fixed words only.
    func openMusicApp() {
        guard let open = onOpenURL else { return }
        let log = playLog
        open(Self.musicAppURL) { opened in
            log.add(opened ? "open music app: opened" : "open music app: no music app, app store page")
            if !opened { open(Self.musicStoreURL) { _ in } }
        }
    }
}
