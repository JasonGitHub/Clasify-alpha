import Foundation

/// The lock screen card's keys (CLA-224).
public enum Transport: Equatable, Sendable { case prev, playPause, next }

public enum Action: Equatable, Sendable {
    case wheel(Int)  // detents, + is clockwise. Quick steps on a list move more rows: see `WheelSpeed`.
    case select, menu, play, next, prev
    /// CLA-224: a key on the iPhone's lock screen card. It acts on the song that plays, the
    /// same as on Now Playing, whatever screen is open in the app.
    case transport(Transport)
    /// The shuffle and repeat icons on Now Playing, and the S and R keys.
    case toggleShuffle, cycleRepeat
    /// CLA-257: a tap (iPhone) or a click (Mac) on Now Playing's cover. Where the service has it
    /// (`LibraryWords.coverOpensAlbum`), the playing song's album opens in Cover Flow's song
    /// panel: the frames under Now Playing become Cover Flow and the panel, with no visible
    /// change. Offline, where no cover flies, MENU's slide comes at once.
    case nowCoverTap
    /// CLA-257: the second step of `.nowCoverTap`. The skin sends it with `coverTapToken` once
    /// Cover Flow's view is under Now Playing. It is MENU, so the cover flies back into the panel
    /// (card AH), but only when nothing changed since the tap.
    case nowCoverFly(token: Int)
    /// CLA-278 (Jason 01:34 JST 12-14, a pilot): MENU held `ClickWheel.keyHoldTime` on the wheel.
    /// It is MENU again and again until the main menu shows (`holdsHome`). Where it cannot go
    /// there, it is one MENU, as a slow press was before. The skin sends it while the finger is
    /// still down; the lift after it sends nothing.
    case holdHome
    /// #809 (Jason 08:17 JST 12-14): the center held `ClickWheel.keyHoldTime` on Now Playing
    /// (`AppState.centerHoldAdds`, the only place the skin lets it hold). Where it cannot add,
    /// such as a hold that arrives after the song or screen changed, it does nothing. Where it
    /// can: offline, a toast; else `.addToLibrary`, which answers with `.libraryAddEnded`.
    case holdCenter
    /// CLA-306: a finger on the iPhone's Cover Flow strip (`Features.coverFlowSwipe`), in covers
    /// (`CoverFlowSwipe`). `.flowDrag` comes when the finger comes down (travel 0) and as it
    /// moves: the travel since it came down, + to the right. A finger that comes down on a
    /// coast stops it there. `.flowLift` is its lift, with the speed in covers per second
    /// (+ toward the last album): a snap or a coast. `.flowTap` is a tap on cover `index`: the
    /// middle one opens its song panel (`.select`), another comes to the middle. A tap with a
    /// finger that stopped a coast only stops it.
    case flowDrag(travel: Double), flowLift(velocity: Double), flowTap(index: Int)
    /// CLA-306: a coast's next cover comes to the middle. The store sends it at each crossing
    /// time of `.flowSteps` while that coast still runs, and once more, `last`, when the coast
    /// ends: then its cover is the middle one and the coast is over. Not the person's input.
    case flowStep(token: Int, last: Bool)
    /// CLA-183, card CS: a key typed on Search (a letter, a number or a space), and Delete
    /// there. On other screens they do nothing.
    case searchType(Character), searchDelete
    case tick  // drives toast and overlay timers
    /// CLA-226: Keep Screen On. The first touch on the dark screen: it only lights the screen.
    case wake
    /// CLA-226: a finger came down anywhere on the lit phone screen, on a control or not. It
    /// starts the 20 s to dark again and does nothing else.
    case touchDown
    /// CLA-226: the app left the front (Control Center, a call, the app switcher, the lock) and
    /// came back. Leaving lights the screen; coming back starts the 20 s again.
    case appInactive, appActive
    /// The playlist list was read: names and track counts, no tracks. nil when the read failed.
    case playlistsLoaded(token: Int, playlists: [Playlist]?)
    /// The tracks of one playlist (or Liked Songs) were read. nil when the read failed.
    case tracksLoaded(token: Int, playlist: String, tracks: [Track]?)
    /// The library's artists were read (card BN). nil when the read failed.
    case artistsLoaded(token: Int, artists: [Playlist]?)
    /// CLA-190: the read of this token failed, with the engine's error number if known. The
    /// store sends it just before the read's nil result, for `use_error`.
    case readFailed(token: Int, status: Int?)
    /// A background re-read that `.refreshPlaylists` or `.refreshTracks` asked for. nil when it
    /// failed: the old rows stay.
    case playlistsRefreshed([Playlist]?)
    case tracksRefreshed(playlist: String, tracks: [Track]?)
    /// CLA-179: the artists, read again for On This Mac's main menu. nil when it failed: the
    /// old rows stay.
    case artistsRefreshed([Playlist]?)
    /// The tracks of the playlist selected on the Playlists screen were read for its covers,
    /// as `.readArtTracks` asked. nil when the read failed: the covers that show stay.
    /// A stale `token` (from before a logout or reset) is ignored.
    case artTracksRead(token: Int, playlist: String, tracks: [Track]?)
    /// The app came to the front. The list on screen and the playlist list are read again
    /// when they are older than `activationStaleAfter`, so a change made in Spotify shows.
    case activated
    /// The session came back after a drop, so changes can be missed. Every read counts as
    /// old, and the lists on screen are read again at once.
    case libraryStale
    /// CLA-202 (Jason 17:40 JST 12-12): the iPhone's main menu covers from the last session, so
    /// the first main menu draws them from the disk cache before the library read ends. They
    /// show only until the real covers are known (`AppState.refreshArt`).
    case coversRemembered([RememberedCover])
    /// The app started. It tries to log in again with the stored login. Before the first
    /// launch setup ends, it shows Hello (card AT) first.
    case launch
    /// The app looked for the Spotify app on this Mac: at launch, on a service switch, and every
    /// 3 s while the `spotifyApp` screen (card BB) shows. When it is found there, setup goes on.
    /// The screen opens only on Spotify; Pick Your Music orders its rows from it on both.
    case spotifyAppFound(Bool)
    /// A track read is this far: `done` of `total` items have their details, on `albums`
    /// albums. The first library read (card AY, changes 141 and 188) counts up with it.
    case readProgress(String, done: Int, total: Int, albums: Int)
    /// Login finished for the attempt whose token is on the `.auth` frame. `ok` is false when it failed.
    case authDone(token: Int, ok: Bool)
    /// The restore that `.launch` or "Check again" started finished.
    case restored(token: Int, ok: Bool)
    /// The login worked, but the account is not Spotify Premium, so it ended (CLA-66). From a
    /// browser login, a restore, "Check again", or a session that found it out later. The
    /// Premium screen shows (card AX, screen 135). The stored login stays for "Check again".
    /// `token` is the attempt of the login or restore, as in `.authDone` and `.restored`, so
    /// a late result of an older attempt is dropped. nil: a session that is in found it out.
    case notPremium(token: Int?)
    case offline(Bool)
    /// The Mac's battery changed, as the app reads it from IOKit. nil when the Mac has no
    /// battery (an iMac or a Mac mini): the title bar shows no battery.
    case batteryChanged(Battery?)
    /// Signs out and forgets the stored login. Send it only when Spotify refuses the refresh
    /// token (it was revoked). Never send it when the hourly access token expires or the
    /// network is down: a restore handles those, and this would delete a working login.
    case expire
    /// CLA-269 (Jason 22:50 JST 12-13): the iPhone's Apple account changed while the app ran.
    /// The music stops, the old account's lists and queue are forgotten, and the new account's
    /// library reads as after a sign in, under the main menu. The phone only
    /// (`Features.accountWatch`): on the Mac it does nothing.
    case accountChanged
    case reset
    /// Reported by the playback engine.
    /// Each carries the `generation` of the `.load` it is about, so a late callback from an earlier load is ignored.
    /// `.trackEnded` means the engine stopped at the end of the context.
    case position(Double, generation: Int), trackEnded(generation: Int)
    /// The engine moved on to another track in the same context (its own next, prev or auto-advance).
    /// `playing` is the engine's play state after the change.
    case trackChanged(String, playing: Bool, generation: Int)
    /// CLA-168: the engine reports its own volume, in percent: on Apple Music, the Mac's output
    /// volume, also when the volume keys change it. Applied only on Apple Music.
    case volumeReported(Int)
    /// CLA-272: the engine reports the audio quality of the song with this ID (nil: none of the
    /// four marks). A report for another song than the current one is late and is dropped.
    case audioBadge(AudioBadge?, track: String)
    /// #809: how the add of the song with this ID ended. Its toast shows only while that song
    /// is still the current one; a late answer for an earlier song shows nothing.
    case libraryAddEnded(LibraryAdd, track: String)
    /// CLA-320: the writer did its checks for the song with this ID and starts Apple's add now
    /// (`LibraryWriter.add(_:willAdd:)`). Its "Added to Library" shows at once, not after the add.
    case libraryAddStarted(track: String)
    /// The details of one track that `.readTrack` asked for. nil when the read failed.
    case trackRead(String, Track?)
    /// CLA-331: the read that `.readResumeSong` asked for: the songs of the saved spot's list
    /// (or the song alone, for no list). nil when the read failed.
    case resumeRead(list: String, track: String, tracks: [Track]?)
    /// The engine found a track that Spotify already plays on this Mac, with no load from
    /// Clasify, for example at launch. It becomes `current`, and Now Playing does not open.
    /// `playlist` is nil when the context is not a playlist or Liked Songs. A load wins.
    case adopted(track: String, playlist: String?, playing: Bool, position: Double, generation: Int)
    /// The engine can't play the load with this `generation`. The message is shown as a toast.
    case playbackFailed(String, generation: Int)
    /// The load with this `generation`, which `.select` started, did not start to play.
    /// Clasify shows again what it showed before the load, or nothing. The message is a toast.
    case loadFailed(String, generation: Int)
    /// The active service's library names its lists with these words (after `.setService`).
    case libraryWords(LibraryWords)
    /// CLA-259: the login or restore with this token found whether the account can play catalog
    /// songs, just before its result. False after a login with no subscription (CLA-253): the
    /// Artists row hides (`catalogPlays`). A late one from an older attempt is dropped.
    case catalogPlays(Bool, token: Int)
    /// The login or restore with this token found no access to the library: the user did
    /// not allow it in the macOS prompt (Apple Music, card BM, change 258).
    case accessDenied(token: Int)
    /// The app read its own signature at launch (card BI v2): a beta, or nil for an ad-hoc build.
    case betaBuild(BetaBuild?)
    /// The launch check of card BV (CLA-125) read the newest beta's build number.
    case latestBeta(Int)
    /// CLA-128: the activation server answered request number `request`. nil: the app's stored
    /// activation, sent before `.launch`. `failure`: why `.offline` came (CLA-180), for analytics only.
    case activation(Activation, request: Int?, failure: ConnectionFailure? = nil)
    /// CLA-143: the login with this token carries the activate page: after it, the tab goes on
    /// to the email page, so Activate opens on 320 and skips 319.
    case loginCarriesActivate(token: Int)
    /// Paid flow: the join page for this Join press (`AppState.payFlow`) did not open: no
    /// connection or no usable answer from `/v1/open`.
    case joinFailed(flow: Int)
    /// Paid flow: `/v1/signout` answered (`ok`) or failed. Only a done call ends the mark.
    case signedOutOfMyPod(ok: Bool)
    /// The Mac App Store version: what StoreKit says now about the unlock
    /// (`com.cappyai.mypod.unlock`), at the start and at each transaction update. Owned unlocks,
    /// as a joined Mac; not owned after it was owned (a refund) locks again.
    case storeOwned(Bool)
    /// The Mac App Store version: the purchase or the restore for this press (`AppState.payFlow`) ended.
    case purchaseEnded(flow: Int, PurchaseResult)
    /// CLA-128: the app came back to the front. On the Activate screen (320, 321 and 322) it
    /// asks the server again (CLA-146), unless a check is on its way.
    case checkActivation
    /// Paid flow: `mypod://open?k=KEY` opened myPod (the "Open myPod" button). The key from
    /// `OpenLink.key(from:)`; it joins this Mac to the purchase when the server takes it.
    case openKey(String)
    /// The skin's first-launch arrival ended, or did not run (card BR, change 288). Hello starts
    /// from now. A second one does nothing.
    case arrived
    /// Card AN.1 (CLA-43, 344): a click or right-click on the menu bar icon. `shown`: the device
    /// window shows now. The answer is `.showWindow` or `.hideWindow`.
    case menuBarClick(shown: Bool)
    /// ⌘W, File › Close, on the device window (Jason OK 15:49 JST 11-22). It hides myPod as a
    /// click on the menu bar icon over a shown myPod does: the answer is `.hideWindow`, and the
    /// music goes on. During the first setup it does nothing: setup always shows in the window.
    case closeWindow
    /// CLA-130 (card BT row 4): Cmd + a two-finger swipe turned the 3D device off its front
    /// (true), or it is back on its front (false). While it is turned, the wheel, the buttons
    /// and the keys do nothing. The angle itself stays in the skin (`K3DTurn`).
    case deviceTurned(Bool)
    /// CLA-97: the player lost control of playback, or got it back. Only for the
    /// `control_lost` and `control_back` events: `.playbackFailed` and the track reports still
    /// drive the screens.
    case controlLost(ControlLoss), controlBack
    /// CLA-203: the Spotify app on this Mac plays (or stopped) while myPod is not in control:
    /// after a loss, or before myPod took over. `song`: a new song started. The engine sends it
    /// on each change; only `day_active` counts it (`outside_songs`, `outside_minutes`).
    case outsideMusic(playing: Bool, song: Bool)
    /// CLA-203: a fact from the engine or the Mac, for the problem timeline (`Timeline`). The
    /// Store records it; the reducer changes nothing.
    case note(EngineNote)
    /// CLA-97: a skin feature that the reducer does not see (the About flip, the take-apart),
    /// for `day_active`.
    case used(Feature)
    /// CLA-97: ms from the process start to the first window, for `app_speed`. The app sends it once.
    case appStarted(ms: Int)
    /// CLA-194: the size of what the start's prefetch read (`Library.prefetch`), for `app_speed`.
    case libraryCounted(LibraryCount)
    /// CLA-97: the app quits normally. The exact day count is saved (`AppState.savedToday`).
    /// CLA-186: `openSeconds` since the process started, for `app_closed`; nil when the app could not read it.
    case willQuit(openSeconds: Double?)
    /// CLA-205: a part of the day goes out. The app sends it when `AppState.daySendDue(at:)` says
    /// so: at the start, then every `daySendEvery`. Today's numbers go out in a `day_active`, as
    /// at a quit, and the counts start again from zero.
    case daySend
    /// CLA-97: a 3D view opened or closed, for the view times of `day_active`. The skin sends it.
    case view3D(View3D, open: Bool)
    /// CLA-97 (Jason 15:55 JST 12-04): one wheel step or one 3D turn start, and how the person gave
    /// it (`InputWay`), for `day_active`. The skin sends it next to the step's `.wheel`.
    case inputUsed(InputWay)
    /// CLA-162: where the device window is now, or nil when the person cannot see it. The app
    /// sends it about once a minute and at each change.
    case window(WindowSpot?)
    /// CLA-97: the sender takes events: a PostHog key is in the build and `analytics.on` is on.
    /// The app sends it at start and when the switch changes.
    case analyticsOn(Bool)
    /// CLA-163: the hints trial switch (`hints.trial`). The app sends it at start.
    case hintsTrial(Bool)
    /// CLA-97 (A4): MetricKit reported crashes or hangs of earlier runs. Only the first
    /// `AppProblem.maxPerLaunch` of a run become events. With `analytics.on` off, the sender drops them.
    case appProblems([AppProblem])
}

/// What the reducer asks the `Player` to do. The `Store` runs these.
public enum Effect: Equatable, Sendable {
    /// CLA-306: send `.flowStep(token:last:)` at each of `times`, seconds after now, while the
    /// coast with `token` runs (`AppState.flowGesture`): one per cover that passes the middle,
    /// then the last one at the coast's end.
    case flowSteps(token: Int, times: [Double])
    /// `context` is the playlist ID the track plays from. The engine uses it as the Spotify play context.
    case load(trackID: String, context: String?, autoplay: Bool, generation: Int)
    case pause, resume, stop
    /// CLA-189: a normal quit while Spotify is the service (`Player.quit`).
    case quitPlayer
    /// The engine owns the play order of a context: it picks the next and previous track.
    case next(generation: Int), prev(generation: Int)  // a skip starts a new generation too
    /// Sent when the setting changes and before each load, so the engine's order follows Clasify's settings.
    case setShuffle(Bool), setRepeat(RepeatMode)
    case seek(Double, generation: Int)  // a seek starts a new generation too
    case setVolume(Int)
    /// Read the playlist list; the result comes back as `.playlistsLoaded` with this token.
    case fetchPlaylists(token: Int)
    /// Read one playlist's tracks; the result comes back as `.tracksLoaded` with this token.
    case fetchTracks(token: Int, playlist: String)
    /// Read the library's artists; the result comes back as `.artistsLoaded` with this token.
    case fetchArtists(token: Int)
    /// Read the playlist list or one playlist's tracks again, past the library's cache, while the
    /// screen shows the old rows. The result comes back as `.playlistsRefreshed` or `.tracksRefreshed`.
    case refreshPlaylists
    case refreshTracks(playlist: String)
    /// CLA-179: read the artists again past the cache (On This Mac only). The result comes back
    /// as `.artistsRefreshed`.
    case refreshArtists
    /// Read one playlist's tracks, through the library's memory cache, for the Playlists
    /// screen's covers. The result comes back as `.artTracksRead`.
    case readArtTracks(token: Int, playlist: String)
    /// Read Liked Songs and the playlist list in the background after a login, so that the
    /// first open is fast. Nothing comes back: the library keeps the result for the next fetch.
    case prefetch
    /// Log in through the browser; the result comes back as `.authDone` with this token.
    case logIn(token: Int)
    /// CLA-143, card BY: the same browser login, on a Mac that still has to activate (Spotify
    /// only). The app first asks for the activate page (at most 2 s) and hands it to the login
    /// page, so the same tab goes on to it. With no page in time, it is `.logIn`.
    case logInActivating(token: Int)
    case cancelLogIn
    /// Open the Spotify app's download page in the browser (card BB).
    case getSpotifyApp
    /// Open Spotify's Premium page in the browser (card AX, screen 135).
    case getPremium
    /// Log in with the stored login; the result comes back as `.restored` with this token.
    /// `ask` false (the launch): a service that would show an access prompt (Apple Music not
    /// asked yet) does not, and answers "not signed in". Only a login or a switch may prompt.
    case restoreSession(token: Int, ask: Bool = true)
    /// Forget the stored login.
    case logOut
    /// Read one track's details, for a track that Spotify plays from outside the library.
    /// The result comes back as `.trackRead`.
    case readTrack(String)
    /// CLA-331: read the songs of `list` (the song `track` alone when `list` is ""), to show
    /// the last run's song. The result comes back as `.resumeRead`.
    case readResumeSong(list: String, track: String)
    /// CLA-331: load and play `trackID` from `at` seconds (nil: its start), for the last run's
    /// song. As `.load` with autoplay, and no sound from before that place.
    case loadAt(trackID: String, context: String?, at: Double?, generation: Int)
    /// #809: add the song with this ID to the library with the store's `LibraryWriter`. The
    /// result comes back as `.libraryAddEnded`.
    case addToLibrary(track: String)
    /// Make this music service the active one in the player and the library (CLA-103). The
    /// store runs it before the effects after it, and answers with `.libraryWords`.
    case setService(MusicService)
    /// Open the Mac's privacy settings for Apple Music (card BM, change 258).
    case openPrivacy
    /// Card CX: About's Report a Problem. On the iPhone it shares the play log (CLA-230); the
    /// Mac App Store version opens a new mail to feedback@getmypod.app.
    case openMail
    /// Open the beta download page in the browser (card BI v2).
    case getNewBeta
    /// Quit the app, from the ended beta (card BI v2, change 234).
    case quit
    /// Card BV (CLA-125): read the newest beta's build number, once. A newer number comes back
    /// as `.latestBeta`; offline, no answer in 5 s or a bad file send nothing (change 314).
    case checkLatestBeta
    /// CLA-128, card BW: open getmypod.app/activate/?d=ID in the browser, where the person types the email.
    case openActivatePage(request: Int)
    /// Paid flow, spec D: open getmypod.app/join/?d=CODE, with a new one-time code from
    /// `/v1/open`. A failure comes back as `.joinFailed(flow:)`. `signIn`: the page opens at
    /// its Sign in step (`&signin=1`), for "Sign in" in Settings (Jason 22:02 JST 12-07).
    case openJoinPage(flow: Int, signIn: Bool = false)
    /// Paid flow: `POST /v1/key` with the link's key. The answer comes back as `.activation`.
    case claimKey(key: String, request: Int)
    /// Paid flow: tell the server that this Mac signed out (`/v1/signout`). The answer comes
    /// back as `.signedOutOfMyPod(ok:)`.
    case signOutOfMyPod
    /// The Mac App Store version: buy the unlock with StoreKit, or restore it (`AppStore.sync`).
    /// The end comes back as `.purchaseEnded(flow:)`.
    case buyApp(flow: Int), restoreApp(flow: Int)
    /// CLA-128: ask where the activation stands; send the mail again. The answer comes back
    /// as `.activation` with this request number.
    case checkActivation(request: Int), sendActivationAgain(request: Int)
    /// Card AN.1 (CLA-43, 344-345): fade the device window in where it was last, or out. The
    /// music goes on.
    case showWindow, hideWindow
    /// CLA-97: send this beta analytics event. The app's sender decides if it goes out.
    case track(BetaEvent)
}

/// Side inputs the reducer reads, injected so tests are deterministic.
public struct Dependencies: Sendable {
    public var now: @Sendable () -> Double
    public var random: @Sendable (Int) -> Int  // uniform in 0..<n
    /// CLA-97: the Mac's time zone, for the day and time bands of `day_active`.
    public var timeZone = TimeZone.current
    /// CLA-303: the main menu's covers move: Reduce Motion is off and the app shows. When false,
    /// the covers keep their set (`AppState.artLoopUntil`). The app sets it; tests leave it on.
    public var artMoves: @Sendable () -> Bool = { true }
    /// CLA-306: waits `seconds` (the store's Cover Flow coast steps). Tests give a fake one.
    public var sleep: @Sendable (Double) async -> Void = { try? await Task.sleep(for: .seconds($0)) }

    public init(now: @escaping @Sendable () -> Double, random: @escaping @Sendable (Int) -> Int) {
        self.now = now; self.random = random
    }

    public static let live = Dependencies(
        now: { Date().timeIntervalSinceReferenceDate },
        random: { Int.random(in: 0..<$0) })
}

/// Rows of 22.5 points fill the list under the 22.5 point title bar, as in the mockup.
public let visibleRows = 9
/// Song lists show two lines a row (title and artist), so fewer rows fit. The count stays
/// the same when the bar shows: the rows get shorter instead. The Mac's count; the iPhone shows
/// more (`Features.twoLineRows`). Activation's row keeps this count on both.
public let trackRows = 5
/// CLA-183, card CS: Search's result rows are 34 points: 4 fit between the search field and
/// the letter strip. The Now Playing bar does not show on Search.
public let searchRows = 4
/// The song rows that show at once in Cover Flow's song panel (card AF): 6, and part of a 7th.
public let panelRows = 6
/// Seconds after a seek in which `.position` ignores a position far from the seek target.
let seekSettle = 3.0
/// Paid flow: a position this close to the end, then this close to the start, is a loop.
let loopSlack = 3.0
/// How far a position can be from the seek target, plus the time since the seek, and still be taken.
let seekSlack = 2.0

/// The most covers that take turns on the main menu.
public let mainArtCount = 8
/// Seconds that each main menu cover shows, and seconds of the fade to the next (as on the
/// device). `MainArt` draws with them; CLA-303's new set after each loop times with them.
public let mainArtSlot = 6.8, mainArtFade = 0.6
/// Seconds after the main menu selection changes before its covers change.
public let artDelay = 0.3

/// Seconds without a wheel turn before a scrub, shuffle or repeat slider goes back to the progress bar.
public let sliderTimeout = 6.0
/// Seconds after a read when opening its screen reads it again in the background.
public let staleAfter = 120.0
/// CLA-179 (Jason 18:19 JST, 11-24): On This Mac reads the Music app library again when the
/// main menu opens and the last read is older than this, so songs added or removed there show.
public let localStaleAfter = 60.0
/// Seconds after a read when the app coming to the front reads that list again.
public let activationStaleAfter = 30.0
/// Card BW, CLA-146: the Activate screen asks the server for 3 minutes (see `activateCheckDelay`),
/// then shows "Check again" (322); "Welcome to the beta" shows for 1.5 s before Your Music.
public let activateChecksFor = 180.0, activateBeat = 1.5
/// CLA-146: a check with no answer after this many seconds no longer blocks the next one. The
/// request itself gives up after 10 s (`ServerActivator`).
public let activateStuckAfter = 12.0
/// CLA-146 (Jason, 18:58 JST 11-19): seconds from one timer check to the next, by the seconds
/// since the checks started: 3 s in minute 1, 10 s in minute 2, 15 s in minute 3, then nil
/// (stop). That is at most 30 checks, as many as the old 30 s for 15 minutes.
public func activateCheckDelay(elapsed: Double) -> Double? {
    if elapsed < 60 { return 3 }
    if elapsed < 120 { return 10 }
    if elapsed < activateChecksFor { return 15 }
    return nil
}
/// Paid flow (Jason 01:08 JST 12-07): a launch build plays this many songs free. A song
/// counts after this many seconds of play; a seek counts as play.
public let freeSongLimit = 3
public let freeSongSeconds = 30.0
/// Paid flow (Jason 23:50 JST 12-07): a launch build also locks after this many seconds of use
/// (the window shows, from the end of setup), if the free songs did not lock it first.
/// 10 minutes (Jason 14:50 JST 12-14: back from the 30 of 11:08 JST the same day; the first
/// buyer met the 10 minute lock and paid later). For the Mac only: the iPhone never counts free
/// time (`AppState.freeCounts` needs `Features.activation` or `Features.storePurchase`).
public let freeTimeLimit = 600.0
/// Paid flow, spec D: "It's yours." holds this long, then the stopped song plays.
public let payJoinedBeat = 2.4
/// Paid flow (CTO, Jason OK 17:25 JST 12-07): seconds from one check to the next while the
/// browser is open, by the seconds since the wait started: 3 s in minute 1, 10 s to minute 3,
/// then 60 s up to `payWaitFor` (the life of the mail link and the Stripe page), then nil: the
/// wait ends and "Join myPod" shows again. At most 20 + 12 + 57 checks.
public let payWaitFor = 3600.0
public func payCheckDelay(elapsed: Double) -> Double? {
    if elapsed < 60 { return 3 }
    if elapsed < 180 { return 10 }
    if elapsed < payWaitFor { return 60 }
    return nil
}
/// Paid flow: a check when the pay screen opens, closes or myPod comes to the front waits at
/// least this long after the last one.
let payAskGap = 5.0
/// The most tracks from outside the library that `AppState.extraTracks` keeps.
public let extraTrackLimit = 50
/// Seconds that a list's scroll bar shows after a wheel step or a screen change.
public let scrollBarTime = 1.5
/// A fast spin in Cover Flow: this many wheel steps within `fastSpinTime` seconds show the
/// big letter (card AG). Change 95: 6 steps within 0.4 s, so a normal quick turn does not
/// start it (it was 4 within 0.6 s).
public let fastSpinSteps = 6
public let fastSpinTime = 0.4
/// Seconds after the last wheel step before Cover Flow hides the big letter.
public let letterTime = 1.0

/// CLA-170: how long Now Playing keeps the earlier song's words for a read with no answer.
let readWait = 3.0

func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { max(lo, min(hi, v)) }

/// Card AN.1 (CLA-43, 348): screens that show myPod when it is hidden by the menu bar icon.
let showsWindow: [Screen] = [.betaSoon, .betaEnded, .betaNew, .activate, .pay]

@discardableResult
public func reduce(_ s: inout AppState, _ action: Action, _ env: Dependencies) -> [Effect] {
    // CLA-202: the phone has no menu bar icon and no 3D device. The app never sends these there;
    // if one comes, it changes nothing.
    switch action {
    case .menuBarClick where !s.features.menuBar: return []
    case .view3D where !s.features.views3D, .deviceTurned where !s.features.views3D: return []
    default: break
    }
    // CLA-226: a dark screen takes no input but the light. The first touch only lights it: the
    // phone shell sends `.wake` and drops the rest of that touch; an input that still comes is
    // taken as the same wake. Both clocks start again, so Now Playing and dark come as after any touch.
    if action == .wake || (s.backlightDark && action.isUserInput) {
        s.backlightDark = false
        (s.lastTouchAt, s.lastInputAt) = (env.now(), env.now())
        return []
    }
    if action == .touchDown {
        if s.keepScreenOn { s.lastTouchAt = env.now() }
        return []
    }
    if action == .appInactive {
        s.appFront = false
        s.backlightDark = false
        s.resumeBox.value.playOnRestore = false  // CLA-338: no music starts by itself when the app is back
        return []
    }
    if action == .appActive {
        s.appFront = true
        s.lastTouchAt = env.now()
        return []
    }
    // CLA-306: a tap on the middle cover is the center press. In its own function, with no
    // second `reduce` call: this frame is near the macOS test stack limit (CLA-187).
    let action = flowFirst(&s, action)
    // CLA-257: the cover tap's second step is MENU, when nothing changed since the tap.
    if case .nowCoverFly(let token) = action {
        guard let tap = s.coverTap, tap.token == token else { return [] }
        s.coverTap = nil
        guard s.stack == tap.stack, s.current == tap.current, s.top.screen == .now else { return [] }
        return reduce(&s, .menu, env)
    }
    // CLA-278: a held MENU is MENU until the main menu shows, so each step acts as a short press
    // does (the Settings service switch, Cover Flow's clean-up, the MENU hint). Where it cannot go
    // to the main menu, it is one MENU, so a slow press still does what MENU did at its lift.
    if action == .holdHome {
        guard s.holdsHome else { return reduce(&s, .menu, env) }
        var fx: [Effect] = []
        for _ in 0..<holdHomeSteps where s.stack.count > 1 {
            let was = (s.stack, s.nowMode)
            fx += reduce(&s, .menu, env)
            if (s.stack, s.nowMode) == was || !s.holdsHome && s.stack.count > 1 { break }
        }
        return fx
    }
    let top = s.top.screen, handOver = s.activateHandOver
    // CLA-97: the first launch, for the setup times. A Mac set up before it has none.
    if action == .launch && !s.setupDone && s.firstLaunchAt == nil { s.firstLaunchAt = env.now() }
    // CLA-97, `app_speed`: not on a launch in setup, as that time holds the person's own login steps.
    if action == .launch && s.setupDone && s.launchedAt == nil { s.launchedAt = env.now() }
    let before = BeforeEvents(s, action), steps = BeforeFirstSteps(s, action)
    // CLA-350: the state swaps into the run and back, so no second owner holds its arrays while
    // the run writes them (a write to a shared array copies the whole array). The run starts
    // with `runStart`, a state made once, so the swap allocates nothing.
    var run = ReducerRun(runStart, action, env)
    swap(&s, &run.s)
    var fx = run.run()
    swap(&s, &run.s)
    fx += searchReads(&s)
    fx += resumeListRead(&s, action)  // CLA-348: before the read-ahead's later keys
    fx += readAheads(&s)
    fx += resumeStep(&s, action)  // CLA-331
    fx += betaEvents(&s, before, fx, now: env.now())
    fx += firstStepEvents(&s, steps, action, fx, now: env.now())
    fx += dayEvents(&s, action, before, now: env.now(), in: env.timeZone)
    // 348: a beta notice or Activate that opens shows a hidden myPod. CLA-153: not Activate
    // that opens through the login hand-over (320), because the browser shows the activate
    // page. A locked Mac at launch still shows it, also on 321.
    if s.top.screen != top && showsWindow.contains(s.top.screen) && !fx.contains(.showWindow)
        && !(s.top.screen == .activate && handOver) { fx.append(.showWindow) }
    // CLA-257: a cover tap whose stack or song changed never flies back: it goes, so it no
    // longer hides the panel's cover under a later Now Playing.
    if let tap = s.coverTap, tap.stack != s.stack || tap.current != s.current { s.coverTap = nil }
    return fx
}

/// CLA-350: the state a `ReducerRun` holds before `reduce` swaps the real state in.
private let runStart = AppState()

/// CLA-350: one run of the reducer for one action. The helpers and the action groups that
/// were nested functions in one 2,394-line `reduceAction` are its `mutating` methods, with the
/// same text: each has its own stack frame, and Swift checks every access to `s` at compile
/// time. `reduce` gives it the state and takes the state back.
struct ReducerRun {
    var s: AppState
    let action: Action
    let env: Dependencies
    let now: Double
    var fx: [Effect] = []
    let offlineStart = "You’re offline right now"
    /// Card CR: the toast on a gray row, a local song whose file is missing.
    let missingFile = "Can’t find this song’s file"

    init(_ s: AppState, _ action: Action, _ env: Dependencies) {
        self.s = s; self.action = action; self.env = env; self.now = env.now()
    }

    /// CLA-350: the top frame, as `s.top`, through the stored `stack`. A read of a computed
    /// `AppState` property puts a whole copy of the state in a debug stack frame (2.6 KB per
    /// place); this `mutating get` reads through `self` in place, so it costs none.
    var top: Frame {
        mutating get { s.stack[s.stack.count - 1] }
        set { s.stack[s.stack.count - 1] = newValue }
    }
}

extension ReducerRun {
    /// A status toast. While a hint shows, it waits until the hint ends (card BA).
    mutating func toast(_ msg: String) {
        if s.hint != nil { s.heldToast = msg; return }
        s.toast = msg; s.toastUntil = now + 1.8
    }
    /// The hint stops. `done`: it ended for good. A toast that waited shows now.
    mutating func endHint(done: Bool) {
        if done, let hint = s.hint { s.hintsDone.insert(hint) }
        s.hint = nil; s.hintAt = 0; s.hintTip = false
        if !s.heldToast.isEmpty { toast(s.heldToast); s.heldToast = "" }
    }
    mutating func fetch(_ screen: Screen) {
        // CLA-120: on the main menu at a launch, before the stored login is back, a list waits
        // in its loading state. Its read starts when the login is back (`.restored`).
        if !s.signedIn && s.restoring { return }
        let key = s.readKey(screen)  // Albums and Cover Flow read `albumsList`, an album itself
        if screen == .yourMusic { s.readDone = 0; s.readTotal = 0; s.readAlbums = 0; s.namesHold = 0; s.firstReadSongs = nil; s.firstReadSongsAt = 0 }  // each first read, or retry, counts from 0
        if screen == .artists { return fx.append(.fetchArtists(token: s.tok)) }
        fx.append(key.isEmpty ? .fetchPlaylists(token: s.tok) : .fetchTracks(token: s.tok, playlist: key))
    }
    /// Opens a list screen. Only a list that this session has not read yet loads.
    mutating func open(_ screen: Screen) {
        if s.isLoaded(screen) {
            s.stack.append(Frame(screen: screen))
            return refreshIfStale(screen)
        }
        s.tok += 1
        s.stack.append(Frame(screen: screen, loading: true, token: s.tok))
        fetch(screen)
    }
    /// CLA-250: Albums and Cover Flow with the Library setting All also show the albums of the
    /// playlist songs, and Artists their artists (step E), which come from the All list. When it was never read (the Mac has no
    /// read-ahead), it reads quietly now; the library's albums show first, and the others join
    /// when it answers, with the selection kept (`keepAlbums`).
    mutating func readAllForAlbums() {
        let all = Playlist.allSongsID
        guard s.albumsHaveAll, s.signedIn, !s.offline, s.artReads[all] == nil else { return }
        // Read before: read again when it is old, as a list on screen does (Codex on #756).
        if s.loadedTracks.contains(all) { return refreshIfStale(.tracks(playlist: all)) }
        s.artTok += 1; s.artReads[all] = s.artTok
        fx.append(.readArtTracks(token: s.artTok, playlist: all))
    }
    /// CLA-250: the All list came in or changed, so Albums and Cover Flow may have more albums:
    /// each keeps its selected album by ID (`old`: the Albums rows before), with no jump.
    mutating func keepAlbums(old: [Row]) {
        keepSelection(on: .albums, old: old)
        keepCoverFlow()
    }
    /// CLA-247: ends Cover Flow's wait for the playlist list. Its open goes on when its albums
    /// are there; while their read still runs, that read's answer ends the load. The albums are
    /// read, so the open never shows the offline look, also when the connection dropped during
    /// the wait (Codex on #753): only the playlist list, which is extra, did not come.
    /// CLA-335: the open waits for the playlist list and the All list; the first answer does not
    /// end it while the other read still runs. `atLimit`: the wait's time is up.
    mutating func endCoverFlowHold(atLimit: Bool = false) {
        guard s.coverFlowHoldAt != nil else { return }
        if !atLimit, top.screen == .coverFlow {
            let all = Playlist.allSongsID
            let forList = s.words.coverFlowPlaylists && s.coverFlowShows == .all
                && !s.playlistsLoaded && s.refreshing.contains(AppState.readKey(.playlists))
            let forAll = s.coverFlowHoldForAll && !s.loadedTracks.contains(all) && s.artReads[all] != nil
            if forList || forAll { return }
        }
        s.coverFlowHoldAt = nil; s.coverFlowHoldForAll = false
        guard top.screen == .coverFlow, top.loading, s.isLoaded(.coverFlow) else { return }
        top.loading = false; top.error = false; top.failStatus = nil
        placeCoverFlow()
    }
    mutating func toggleShuffle() { s.shuffle.toggle(); fx.append(.setShuffle(s.shuffle)) }
    mutating func setRepeat(_ mode: RepeatMode) {
        if mode != s.repeatMode { s.repeatMode = mode; fx.append(.setRepeat(mode)) }
    }

    /// Card BI v2: the warning once on day 27 (change 233), over the screen that shows; on day
    /// 30 the beta ends (234). The ended screen replaces everything, and nothing plays.
    mutating func checkBeta() {
        guard s.features.betaNotices, s.beta != nil else { return }  // CLA-202: not on the phone
        // Jason 12-06: a launch build has no warning and no end (`timedBeta` is nil).
        if let end = s.timedBeta?.endsAt, now >= end {
            guard top.screen != .betaEnded else { return }
            stop()
            if s.hint != nil { endHint(done: false) }
            s.beatUntil = 0; s.toast = ""; s.toastUntil = 0
            s.stack = [Frame(screen: .betaEnded)]
        } else if let beta = s.timedBeta, now >= beta.warnsAt && s.betaWarned != beta.signed && s.canWarnBeta {
            s.betaWarned = beta.signed
            s.betaWarnedNow = true
            s.stack.append(Frame(screen: .betaSoon))
        } else if s.newBetaWaits && s.canWarnBeta {
            // Card BV, change 312: over the screen that shows. Music goes on as it was.
            s.betaNoticed = s.newBetaNow
            s.betaNoticedNow = true
            s.stack.append(Frame(screen: .betaNew))
        }
    }
    mutating func apply() {
        // Change 234: the ended beta takes only the wheel and its rows.
        if top.screen == .betaEnded {
            switch action {
            case .wheel, .select, .tick, .batteryChanged, .betaBuild, .latestBeta, .arrived, .menuBarClick, .closeWindow, .deviceTurned: break
            default: return
            }
        }
        // Paid flow, spec D: the pay screen takes only center (or a click) and MENU. The wheel
        // does nothing, and nothing starts to play under it. Reads and answers still come in.
        if top.screen == .pay {
            switch action {
            case .select:
                switch s.payStep {
                case .join, .failed: startJoin()
                case .waiting: if s.paySignIn { leavePay() } else { cancelJoin() }
                case .joined: break
                }
                return
            case .menu:
                if s.payStep == .waiting && !s.paySignIn { cancelJoin() } else if s.payStep != .joined { leavePay() }
                return
            case .wheel(let delta):
                // The Mac App Store version: the wheel moves between "Join myPod" and the Restore
                // line, also after "That didn't work.".
                if s.features.storePurchase && (s.payStep == .join || s.payStep == .failed) && delta != 0 {
                    top.sel = delta > 0 ? AppState.payRestoreRow : 0
                }
                return
            case .play, .next, .prev, .transport, .toggleShuffle, .cycleRepeat, .searchType, .searchDelete, .adopted: return
            default: break
            }
        }
        switch action {  // change 312: a key or a wheel turn; a later beta answer shows nothing
        case .wheel, .select, .menu, .play, .next, .prev, .toggleShuffle, .cycleRepeat, .searchType, .searchDelete, .nowCoverTap,
            .flowDrag, .flowLift, .flowTap: s.touched = true
        default: break
        }
        switch action {  // CLA-173: another input ends a start that waits on the covers
        case .wheel, .select, .menu, .next, .prev, .toggleShuffle, .cycleRepeat, .nowCoverTap, .flowDrag, .flowLift, .flowTap:
            if s.startOnCovers { s.startOnCovers = false; s.startToken = nil }
        case .transport:
            // CLA-224 (Codex on #731): a lock card key is the latest word on the music, so a list
            // start that still waits for its read is dropped: a late read must not undo a pause.
            s.startOnCovers = false; s.startToken = nil
        default: break
        }
        // CLA-347: while the empty Now Playing waits for its song, only MENU acts (and hold
        // MENU, which goes home). The lock card's keys act on the song that plays, as built.
        if nowLoadingIgnores(s, action) { return }
        // CLA-187: each group of actions has its own function, so its own debug stack frame. One
        // frame for all of them came near the 512 KB of macOS test threads (reducer stack limit).
        switch action {
        case .wheel: applyWheel()
        case .select: applySelect()
        case .nowCoverTap: applyCoverTap()
        case .flowDrag, .flowLift, .flowTap, .flowStep: applyFlowFinger()
        case .nowCoverFly, .holdHome: break  // `reduce` makes them MENU
        case .wake, .touchDown, .appInactive, .appActive: break  // CLA-226: `reduce` takes them
        case .holdCenter:
            // #809: only where the skin lets the center hold. A late hold does nothing.
            guard s.centerHoldAdds, let id = s.current?.track else { break }
            if s.offline { toast(offlineStart); break }
            // CLA-320: the song's add runs: no second add; its "Added to Library" again if it showed.
            if let shown = s.addsRunning[id] {
                if shown { toast(LibraryAdd.added.toast) }
                break
            }
            s.addsRunning[id] = false
            fx.append(.addToLibrary(track: id))
        case .menu, .searchType, .searchDelete, .toggleShuffle, .cycleRepeat, .play, .next, .prev, .transport: applyButtons()
        case .tick, .position, .volumeReported, .audioBadge, .libraryAddEnded, .libraryAddStarted, .trackEnded, .trackChanged, .trackRead, .resumeRead, .adopted, .playbackFailed, .loadFailed: applyPlayback()
        case .artistsLoaded, .readFailed, .libraryCounted, .artistsRefreshed, .playlistsLoaded, .playlistsRefreshed, .activated, .libraryStale, .coversRemembered, .tracksRefreshed, .artTracksRead, .tracksLoaded: applyLibrary()
        case .launch, .readProgress, .spotifyAppFound, .restored, .notPremium, .authDone, .offline, .batteryChanged, .betaBuild, .libraryWords, .catalogPlays, .accessDenied, .expire, .accountChanged, .menuBarClick, .closeWindow, .deviceTurned, .controlLost, .used, .willQuit, .view3D, .window, .analyticsOn, .hintsTrial, .appProblems, .appStarted, .controlBack, .arrived, .reset, .outsideMusic, .note, .daySend, .inputUsed: applySession()
        case .activation, .joinFailed, .signedOutOfMyPod, .storeOwned, .purchaseEnded, .loginCarriesActivate, .checkActivation, .openKey, .latestBeta: applyAccount()
        }
    }
    @inline(never) mutating func applyWheel() {
        switch action {
        case .wheel(let d):
            if top.screen == .now {
                guard let c = s.current else { return }
                switch s.nowMode {
                case .scrub:
                    let end = s.track(c).map { max($0.duration - 1, 0) } ?? .infinity  // unknown track: the engine clamps
                    s.t = clamp(s.t + Double(d * 5), 0, end)
                    s.overlayUntil = now + sliderTimeout
                    seek(s.t)
                case .shuffle:  // the slider: Off on the left, Songs on the right
                    s.overlayUntil = now + sliderTimeout
                    if d != 0 && (d > 0) != s.shuffle { toggleShuffle() }
                case .repeatMode:  // the slider: Off, One, All
                    s.overlayUntil = now + sliderTimeout
                    let order = RepeatMode.sliderOrder
                    let i = order.firstIndex(of: s.repeatMode) ?? 0
                    setRepeat(order[clamp(i + d.signum(), 0, order.count - 1)])
                case .volume:
                    s.volume = clamp(s.volume + d * 5, 0, 100)
                    s.overlayUntil = now + 1.5
                    fx.append(.setVolume(s.volume))
                }
                return
            }
            if top.screen == .coverFlow { return moveCoverFlow(d, wheel: true) }
            if top.screen == .color || top.screen == .pickBody {
                if s.colorTurnAt == 0 { s.colorTurnAt = now }  // card AW: the first turn
            }
            if top.screen == .about {
                // Change 210: a turn wakes a sleeping capybara with a wave, and does not scroll.
                let pose = s.aboutPose(at: now)
                if pose.pose == .sleep { s.aboutWaveAt = now; return }
                // Card BF, change 207: one step a turn, however fast. A step that moves shows
                // the scroll bar for 1.5 s.
                let off = clamp(top.off + d.signum(), 0, AppState.aboutSteps)
                if off != top.off { top.off = off; s.scrollUntil = now + scrollBarTime }
                if pose.pose != .wave { s.aboutIdleAt = now; s.aboutIdleHold = pose }  // any turn restarts the idle clock
                return
            }
            if case .license(let i) = top.screen {
                // Change 213: the text moves as a list does, quick steps more lines.
                let off = clamp(top.off + d * s.wheelSpeed.rows(at: now), 0, AppState.licenseSteps(i))
                if off != top.off { top.off = off; s.scrollUntil = now + scrollBarTime }
                return
            }
            guard top.screen.isList, !top.loading, !top.error else { return }
            let n = s.rows(for: top).count
            guard n > 0 else { return }
            // CLA-183: on Search, the first turn selects the first row.
            if top.screen == .search && !s.searchPicked { s.searchPicked = true; top.sel = 0; top.off = 0; return }
            // On a list, quick steps move more rows. On Now Playing, a step stays one step.
            let sel = clamp(top.sel + d * s.wheelSpeed.rows(at: now), 0, n - 1)
            top.off = clamp(top.off, sel - s.shownRows + 1, sel)
            top.sel = sel
            s.scrollUntil = now + scrollBarTime
        default: break
        }
    }
    /// CLA-257: the frames under Now Playing become Cover Flow on the playing song's album and
    /// that album's song panel, as if the person had opened the panel from Cover Flow and picked
    /// the song. Nothing changes on screen: the skin's `.nowCoverFly` then flies the cover back.
    /// An album that Cover Flow does not show changes nothing.
    @inline(never) mutating func applyCoverTap() {
        guard let (album, index) = s.coverTapAlbum, let ref = s.current, let song = s.track(ref) else { return }
        let panel = Screen.albumPanel(album: album)
        s.letterUntil = 0; s.coverFlowSteps = []
        s.coverFlowAlbum = album
        s.nowMode = .volume; s.overlayUntil = 0  // MENU goes back at once, not out of a slider
        var coverFlow = Frame(screen: .coverFlow)
        coverFlow.sel = index
        var frames = [s.stack[0], coverFlow]
        if s.isLoaded(panel) {
            frames.append(Frame(screen: panel))
            if let row = s.panelRow(of: song, in: album) {
                frames[2].sel = row
                frames[2].off = max(row - s.panelRowsShown + 1, 0)
            }
            s.panelSong = nil
        } else {
            // Not read yet (CLA-250: an album seen only in playlists): it loads as it does from
            // Cover Flow, and selects the song when the read comes in (`finishLoad`).
            s.tok += 1
            frames.append(Frame(screen: panel, loading: true, token: s.tok))
            s.panelSong = PanelSong(album: album, song: song)
        }
        frames.append(top)
        s.stack = frames
        if s.isLoaded(panel) { refreshIfStale(panel) } else { fetch(panel) }
        guard s.canFly else {
            // Offline no cover flies, so no Cover Flow view comes under Now Playing: MENU's slide now.
            s.stack.removeLast()
            return
        }
        s.tapTok += 1
        s.coverTap = CoverTap(token: s.tapTok, stack: s.stack, current: ref)
    }
    /// CLA-306: the finger on the Cover Flow strip. The middle cover (`sel`) follows the
    /// strip, so the names, the step ticks and the cover loads come as with the wheel.
    @inline(never) mutating func applyFlowFinger() {
        let count = s.coverFlowAlbums.count
        guard s.flowTakes, count > 0 else { s.flowGesture = nil; return }
        func middle(_ index: Int) {
            let sel = clamp(index, 0, count - 1)
            top.sel = sel
            s.coverFlowAlbum = s.coverFlowAlbums[sel].id
            s.letterUntil = 0; s.coverFlowSteps = []  // a swipe shows no big letter
        }
        switch action {
        case .flowDrag(let travel):
            let start: Double
            switch s.flowGesture {
            case .drag(let first, _): start = first
            case .coast(let coast, let at, _): start = coast.pos(at: now - at); s.flowCaught = true  // the finger stops it
            case nil: start = Double(top.sel); s.flowCaught = false
            }
            s.flowGesture = .drag(start: start, travel: travel)
            middle(Int(CoverFlowSwipe.pos(start: start, travel: travel, count: count).rounded()))
        case .flowLift(let velocity):
            guard case .drag(let start, let travel) = s.flowGesture else { return }
            switch CoverFlowSwipe.release(pos: CoverFlowSwipe.pos(start: start, travel: travel, count: count), velocity: velocity, count: count) {
            case .snap(let target):
                s.flowGesture = nil
                middle(target)
            case .coast(let coast):
                s.flowTok += 1
                s.flowGesture = .coast(coast, at: now, token: s.flowTok)
                fx.append(.flowSteps(token: s.flowTok, times: coast.crossings.map(\.time) + [coast.duration]))
            }
        case .flowStep(let token, let last):
            guard case .coast(let coast, _, let running) = s.flowGesture, running == token else { return }
            if last {
                // The end: its cover, also when a crossing step was missing (CTO on #878).
                s.flowGesture = nil
                if top.sel != coast.target { middle(coast.target) }
            } else {
                middle(top.sel + (coast.target > top.sel ? 1 : coast.target < top.sel ? -1 : 0))
            }
        case .flowTap(let index):
            // The middle one became `.select` in `reduce`. A tap that stopped a coast only stops it.
            s.flowGesture = nil
            if s.flowCaught { s.flowCaught = false; return }
            middle(index)
        default: break
        }
    }
    @inline(never) mutating func applySelect() {
        switch action {
        case .select:
            if top.screen == .about {
                // Change 210: a press wakes the capybara, or near the top makes it wave. From
                // `aboutLicensesStep` it opens Licenses (change 213); at `aboutStatusStep`,
                // Activation when the Status row opens (card BF.2).
                let pose = s.aboutPose(at: now)
                if pose.pose == .sleep {
                    s.aboutWaveAt = now
                } else if top.off == AppState.aboutStatusStep && s.features.mailReport {
                    fx.append(.openMail)  // card CX: the phone's Report a Problem row; About stays
                } else if top.off >= AppState.aboutLicensesStep || (top.off == AppState.aboutStatusStep && s.aboutStatus.opens) {
                    // Change 213: the Licenses list; card BF.2 (change 361): Activation. The pose
                    // waits as it is until About shows again. A press while it waves leaves it
                    // standing, as the wave's end would.
                    s.aboutIdleHold = pose.pose == .wave ? AboutPoseNow(pose: .stand, since: now, from: .wave, cut: true) : pose
                    s.stack.append(Frame(screen: top.off >= AppState.aboutLicensesStep ? .licenses : .activation))
                } else if pose.pose != .wave {
                    s.aboutWaveAt = now
                }
                return
            }
            if top.screen == .activate && s.activateStep == .confirmed { s.activatedAt = 0; return setupNext() }  // 323: a press goes on
            if top.screen == .now {
                s.nowMode = s.nowMode.next  // volume, scrub, shuffle, repeat, then volume again
                s.overlayUntil = now + (s.nowMode == .volume ? 1.5 : sliderTimeout)
                return
            }
            if top.error {  // retry
                s.tok += 1
                if s.shuffleToken == top.token { s.shuffleToken = s.tok }  // a pending shuffle follows the retry
                if s.startToken == top.token { s.startToken = s.tok }
                top.loading = true; top.error = false; top.token = s.tok
                top.failStatus = nil  // CLA-190: a new read starts with no number
                fetch(top.screen)
                return
            }
            if top.screen == .loggedIn {  // card AX: a press goes on at once
                s.beatUntil = 0
                return setupNext()
            }
            if top.screen == .spotifyApp && s.spotifyApp == true { return leaveSpotifyApp() }  // "Linked": on at once
            if top.screen == .premium && s.premiumFound {  // "Premium": on at once
                s.beatUntil = 0
                return setupNext()
            }
            if top.screen == .yourMusic && s.setupDone {  // "You’re all set": on at once
                s.beatUntil = 0
                s.stack = [Frame(screen: .main)]
                return
            }
            if top.screen == .hello {  // card AT: a press begins setup
                if s.bodyOn { return openSetupPick(.pickBody) }  // CLA-196: Pick Your myPod first
                return colorStep()
            }
            if top.screen == .coverFlow {
                // The cover turns over into the song panel with the album's songs (card AF).
                let albums = s.coverFlowAlbums
                guard !top.loading, albums.indices.contains(top.sel) else { return }
                s.letterUntil = 0; s.coverFlowSteps = []  // so MENU comes back with no letter
                return open(.albumPanel(album: albums[top.sel].id))
            }
            guard top.screen.isList, !top.loading else { return }
            let rows = s.rows(for: top)
            guard rows.indices.contains(top.sel) else { return }
            // CLA-183: on Search, the first Return selects the first row; the next opens it.
            if top.screen == .search && !s.searchPicked { s.searchPicked = true; top.sel = 0; top.off = 0; return }
            switch rows[top.sel] {
            case .logIn:
                s.authAttempt += 1
                s.stack.append(Frame(screen: .auth, token: s.authAttempt))
                logIn()
            case .getSpotifyApp: fx.append(.getSpotifyApp)
            case .checkPremium:
                // Card AX, screen 135: the cable's light flows once, and Clasify logs in again
                // with the stored login. Still no Premium: nothing else changes.
                s.premiumAt = now
                guard !s.restoring else { return }
                s.authAttempt += 1; s.restoring = true
                fx.append(.restoreSession(token: s.authAttempt))
            case .getPremium: fx.append(.getPremium)
            case .premiumLogOut: leavePremium()
            case .openBrowser, .tryAgain:
                // A new login opens the browser again. The bridge stops the older one, and
                // the new token makes its `.authDone` stale.
                s.authAttempt += 1
                s.stack[s.stack.count - 1] = Frame(screen: .auth, token: s.authAttempt)
                logIn()
            case .nowPlaying: s.stack.append(Frame(screen: .now)); s.nowMode = .volume
            case .coverFlow:
                open(.coverFlow)
                readAllForAlbums()
                // CLA-220: with the playlists in Cover Flow, the playlist list reads too when it is old.
                let playlists = AppState.readKey(.playlists)
                if s.words.coverFlowPlaylists && s.coverFlowShows == .all {
                    refreshIfStale(.playlists)
                    // CLA-247: a list never read in this session, with its read running: the open
                    // holds in its loading look, so the playlists are there when the covers show.
                    if !s.playlistsLoaded && s.refreshing.contains(playlists) {
                        if !top.loading { s.tok += 1; top.loading = true; top.token = s.tok }
                        s.coverFlowHoldAt = now
                    }
                }
                // CLA-335 (Jason "Ok" 12-15, A, the phone): the All list never read, with its read
                // running (the launch read, or the one just started): the open holds too, so its covers
                // show once, complete. At most `coverFlowAllHoldLimit`; a later answer still joins
                // (`keepAlbums`). The Mac is unchanged (not approved there).
                let all = Playlist.allSongsID
                if s.features.readAhead && s.albumsHaveAll && !s.loadedTracks.contains(all),
                    let read = s.artReads[all], read != s.coverFlowAllHoldRead {  // once per read
                    if !top.loading { s.tok += 1; top.loading = true; top.token = s.tok }
                    s.coverFlowHoldAt = now; s.coverFlowHoldForAll = true; s.coverFlowAllHoldRead = read
                }
                if !top.loading { placeCoverFlow() }
            case .playlists: open(.playlists)
            case .artists: open(.artists); readAllForAlbums()  // CLA-250 step E: the outside artists too
            case .songs: open(.tracks(playlist: s.shuffleTarget))  // CLA-223: the Songs setting
            case .artist(let id): open(.tracks(playlist: s.artistList(id)))  // CLA-259: or its popular songs
            case .albums: open(.albums); readAllForAlbums()
            case .album(let id): open(.tracks(playlist: id))
            case .likedSongs: open(.tracks(playlist: Playlist.likedSongsID))
            case .shuffleSongs: shuffleSongs()
            case .settings: s.stack.append(Frame(screen: .settings)); s.pendingService = nil
            case .search:  // CLA-183: an empty query and no row selected
                s.searchQuery = ""; s.searchPicked = false
                s.stack.append(Frame(screen: .search))
            case .foundSong(let id, let list):
                if s.offline { return toast(offlineStart) }
                play(list, id)
            case .playlist(let id): open(.tracks(playlist: id))
            case .track(let id):
                if s.offline { return toast(offlineStart) }
                guard let list = top.screen.songList else { return }
                // Card CR: a gray row (its file is missing) plays nothing.
                if s.tracks(in: list).first(where: { $0.id == id })?.missing == true { return toast(missingFile) }
                play(list, id)
            case .service: s.pendingService = s.features.service(after: s.pendingService ?? s.service)  // applied when Settings closes
            case .shuffle: toggleShuffle()
            case .repeatMode: setRepeat(s.repeatMode.next)
            case .skin: s.skin = s.skin.next  // not in the Settings rows until Dark and Aqua exist
            case .songsScope: s.songsScope = s.songsScope.next  // CLA-223
            case .deviceColor:  // CLA-196: the shown body's colors, in a loop
                let colors = s.shownBody.colors
                s.color = colors[((colors.firstIndex(of: s.color) ?? -1) + 1) % colors.count]
            case .body: if s.bodyOn { s.setBody(s.body.next) }  // CLA-196: the device keeps its one color
            case .clicker: s.clicker.toggle()
            case .lockScreen: s.lockScreen.toggle()  // CLA-224: the phone shell ends or starts the card
            case .audioQuality: s.audioQuality.toggle()  // CLA-272: Now Playing shows or hides the mark
            case .screenGlass: s.screenGlass = s.screenGlass.next  // CLA-227: the skin redraws the background
            case .keepScreenOn: s.keepScreenOn.toggle()  // CLA-226: the phone shell sets the idle timer
            case .coverFlowShows: s.coverFlowShows = s.coverFlowShows.next  // CLA-220
            case .artistShows: s.artistShows = s.artistShows.next  // CLA-259: the next artist open uses it
            case .menuBar: s.menuBar.toggle()  // card AN.1, 346: the app adds or takes away the icon
            case .pickBody(let body):  // CLA-196: a press saves the body, then its colors
                s.setBody(body)
                colorStep()
            case .color(let color):  // card AW: a press saves the color, then the music pick (card BM, 257)
                s.color = color
                afterColor()
            case .pickService(let service):
                if service != s.service { use(service); fx.append(.setService(service)) }
                if service == .spotify {
                    // Today's Log In. After a log out on Apple Music, a Spotify login that is
                    // still stored goes on with no browser: "Signing in…" first. In the first
                    // setup, the launch already tried the stored login.
                    s.stack.append(Frame(screen: .login))
                    if s.setupDone { s.authAttempt += 1; s.restoring = true; fx.append(.restoreSession(token: s.authAttempt)) }
                } else {
                    // Change 258: the macOS prompt shows over this screen. Its answer comes
                    // back with this screen's token.
                    s.authAttempt += 1
                    s.stack[s.stack.count - 1].token = s.authAttempt
                    logIn()
                }
            case .openPrivacy: fx.append(.openPrivacy)
            case .getNewBeta:  // the warning closes; the ended screen stays
                fx.append(.getNewBeta)
                if top.screen == .betaSoon || top.screen == .betaNew { s.stack.removeLast() }
            case .later: s.stack.removeLast()
            case .openActivate, .openActivateAgain, .useAnotherEmail: openActivatePage()
            case .tryActivateAgain:  // 324 (mail busy) opens the page again, because the email is typed there; 327 asks
                if s.activation == .offline { startActivateChecks(); askActivation(Effect.checkActivation, pressed: true) } else { openActivatePage() }
            case .sendAgain: let step = s.activateStep; startActivateChecks(); showActivateStep(since: step); askActivation(Effect.sendActivationAgain, pressed: true, check: false)
            case .checkMail:  // 322, 325, 326: the checks start again
                let step = s.activateStep; startActivateChecks(); showActivateStep(since: step); askActivation(Effect.checkActivation, pressed: true)
            case .cancelActivate: cancelActivate()
            case .quit: fx.append(.quit)
            case .useSpotify: switchService(to: .spotify)  // change 262
            case .checkLibrary:  // card CR: the screen stays until the new read finds songs
                if s.refreshing.insert(Playlist.libraryID).inserted { fx.append(.refreshTracks(playlist: Playlist.libraryID)) }
            case .pickYourMusic: logOut()  // card CR: as a log out on Apple Music, to Pick Your Music
            case .about:
                // Card BF: it opens at the top. The scroll bar shows from 0.3 s for 1.5 s.
                s.stack.append(Frame(screen: .about))
                s.aboutAt = now; s.scrollUntil = now + 0.3 + scrollBarTime
                s.aboutWaveAt = now + AppState.aboutWaveDelay; s.aboutIdleAt = 0  // change 210: it waves hello
            case .license(let i): s.stack.append(Frame(screen: .license(i)))  // change 213: its text
            case .activatedAs: break  // card BF.2: the one row of Activation does nothing
            case .logOut: s.stack.append(Frame(screen: .confirm))
            case .cancel:
                if top.screen == .auth { fx.append(.cancelLogIn) }
                s.stack.removeLast()
            case .confirmLogOut: logOut()
            case .signIn: signInFromSettings()
            case .signOut: s.stack.append(Frame(screen: .confirm))
            case .confirmSignOut: signOutOfMyPod()
            }
        default: break
        }
    }
    mutating func run() -> [Effect] {
        let before = (s.stack.count, top.screen, top.loading)
        // CLA-347: the read of the empty Now Playing that is on top (its token).
        let arriving = nowLoadingToken(s)
        let playHintDone = s.hintsDone.contains(.playPause)
        let tourShown = s.hint?.isTour == true && s.hintTip ? s.hint : nil  // its words showed
        // Change 288: while the device arrives, the wheel, the buttons and the keys do nothing,
        // and the tour and hints do not see them either. CLA-130: the same while it is turned.
        if !s.arrived || s.deviceTurned {
            switch action {
            case .wheel, .select, .menu, .play, .next, .prev, .toggleShuffle, .cycleRepeat, .searchType, .searchDelete, .nowCoverTap,
                .flowDrag, .flowLift, .flowTap, .flowStep: return []
            default: break
            }
        }
        let wasOverPanel = s.nowOverPanel || s.nowOverCovers
        let wasSignedIn = s.signedIn
        let rowBefore = s.halfRow
        let wasOffline = s.offline
        let artBefore = (s.artRow, s.library, s.current, s.loadedTracks, s.extraTracks, s.mainArt)  // copies share storage, so this is cheap
        let searchBefore = SearchInputs(s)
        apply()
        searchAfter(&s, searchBefore, now: now)
        // CLA-179, card CR: On This Mac reads the whole library when its main menu opens, also with
        // no covers. Empty, "No songs yet" takes the main menu's place until a read finds songs.
        let library = Playlist.libraryID
        if s.service == .local && s.signedIn && !s.offline && s.stack.count == 1 && top.screen == .main
            && (before.1 != .main || !wasSignedIn) {
            if !s.loadedTracks.contains(library) {
                if s.artReads[library] == nil {
                    s.artTok += 1; s.artReads[library] = s.artTok
                    fx.append(.readArtTracks(token: s.artTok, playlist: library))
                }
            } else {
                // Read before: every list read so far reads again quietly when older than
                // `localStaleAfter` (the app shares one library read between them). The rows stay
                // until the answers come; the playing song and its queue do not change.
                for key in s.loadedTracks.sorted() { refreshIfStale(.tracks(playlist: key), after: localStaleAfter) }
                if s.playlistsLoaded { refreshIfStale(.playlists, after: localStaleAfter) }
                // The artists are read once a session on other services (card BN); here they
                // follow the library, so a new artist shows with its songs.
                let artists = AppState.artistsKey
                if s.artistsLoaded && now - (s.readAt[artists] ?? 0) >= localStaleAfter && !s.refreshing.contains(artists) {
                    s.refreshing.insert(artists)
                    fx.append(.refreshArtists)
                }
            }
        }
        // The iPhone's idle jump: Now Playing opens over the screen that shows. The slide below
        // gives it the built way there (a push, or the built cover fly from Cover Flow).
        // CLA-226: the dark clock runs only while Keep Screen On is on, so the state is as before when it is Off.
        if s.keepScreenOn && (action.isUserInput || action == .launch) { s.lastTouchAt = now }
        if action.isUserInput { s.lastInputAt = now }
        // CLA-226: the clock of the 2 minute rule. It starts at the first action with no song playing.
        // CLA-226: the stop clock runs only while Keep Screen On is on, so the state is as before when it is Off.
        if s.isPlaying || !s.keepScreenOn { s.playStoppedAt = nil } else if s.playStoppedAt == nil { s.playStoppedAt = now }
        if case .tick = action, s.idleNowDue(at: now) {
            s.stack.append(Frame(screen: .now)); s.nowMode = .volume
            s.lastInputAt = now  // MENU back gives a new full wait
        }
        // CLA-226: 20 s with no touch, the screen goes dark; it lights when it may no longer stay dark.
        if case .tick = action {
            if s.darkDue(at: now) { s.backlightDark = true } else if s.litDue(at: now) { s.backlightDark = false }
        }
        if s.localEmpty && s.signedIn && s.stack.count == 1 && top.screen == .main { s.stack = [Frame(screen: .noSongs)] }
        if top.screen == .noSongs && !s.localEmpty { s.stack = [Frame(screen: .main)] }
        // A new screen slides in: from the right when it opens, from the left on a way back.
        // The screen after a login counts as opening. A reset and the first screen at launch do not slide.
        let slides = switch action {
        case .reset, .launch: false
        case .nowCoverTap: top.screen != .now  // CLA-257: only the frames under Now Playing change, except offline
        // CLA-347: the song of the empty Now Playing came: the same screen fills in, with no slide.
        default: !nowPlayingFilledIn(s, action, arriving, before.0)
        }
        if slides && (s.stack.count, top.screen) != (before.0, before.1) {
            s.navSeq += 1
            s.navForward = s.stack.count >= before.0 || (s.signedIn && !wasSignedIn)
            if top.screen == .hello { s.navForward = false }  // Hello is only ever gone back to (CLA-62)
            if top.screen == .premium { s.navForward = true }  // screen 135 opens after a login
            if before.1 == .premium && top.screen == .login { s.navForward = false }  // back from screen 135
            if case .nowCoverTap = action { s.navForward = false }  // CLA-257 offline: a way back, as MENU
            // Between a half screen and a full one, the whole screen moves; otherwise only the content.
            // Hello has no title bar, so the whole screen moves to and from it too (CLA-62).
            let whole = s.isHalf(before.1) != s.isHalf(top.screen) || before.1 == .hello || top.screen == .hello
            if whole { s.wholeSeq += 1 }
            // The cover flies only to and from a Now Playing that shows the panel's album, or the
            // middle album of the covers (card CI).
            let fly = before.1 == .now ? wasOverPanel : s.nowOverPanel || s.nowOverCovers
            s.navMove = AppState.move(between: before.1, and: top.screen, whole: whole, fly: fly)
        }
        // A list shows its scroll bar for a moment when it appears: on a new screen, or when its
        // load ends. A reset starts with no bar.
        let listShows = top.screen.isList && !top.loading && !top.error
        if case .reset = action {} else if listShows && (s.stack.count, top.screen, top.loading) != before {
            s.scrollUntil = now + scrollBarTime
        }
        // The covers of a half screen: on the main menu, new random ones when the menu opens.
        // On both, the selected row's covers a moment after the selection changes. On Playlists,
        // the covers that show stay until the selected playlist's tracks are read.
        // Picking them reads the whole library, so it runs only when something they use changed.
        if case .reset = action {} else if s.isHalf(top.screen) {
            let opened = before.1 != top.screen || before.0 != s.stack.count
            if opened && top.screen == .main {
                s.artSeed = env.random(1 << 30); s.artRow = s.mainRow; s.artUntil = 0
                s.artSkip = []; s.artAvoid = nil  // CLA-303: a fresh set, as before
                s.artPicked = nil  // CLA-315: and picked again
            } else if s.halfRow != rowBefore || opened {
                s.artUntil = now + artDelay
            }
            if opened || (s.artRow, s.current, s.loadedTracks) != (artBefore.0, artBefore.2, artBefore.3) || s.library != artBefore.1 || s.extraTracks != artBefore.4 {
                s.refreshArt()
            }
            // The list that the covers come from: the selected playlist or artist, or `albumsList` for the main
            // menu's rows (see `refreshArt`), which nothing else reads at first open.
            let artList: String? = switch s.artRow {
            case .playlist(let id)?, .artist(let id)?: id  // CLA-222: an artist reads as Playlists does
            case .nowPlaying?, nil: nil
            default: top.screen == .main ? s.albumsList : nil  // Playlists picks a playlist soon
            }
            // Read when the covers move to a list or the app comes back online, not on each
            // tick, so a failed read is tried again only when the row is selected again. CLA-120:
            // the main menu at launch shows before the stored login is back: its read waits for it.
            let signsIn = !wasSignedIn && s.signedIn
            if let id = artList, opened || s.artRow != artBefore.0 || (wasOffline && !s.offline) || signsIn,
                s.signedIn, !s.loadedTracks.contains(id), !s.offline, s.artReads[id] == nil {
                s.artTok += 1; s.artReads[id] = s.artTok
                fx.append(.readArtTracks(token: s.artTok, playlist: id))
            }
        }
        // CLA-303: the main menu's covers change set after each loop of `MainArt`.
        if case .reset = action {} else {
            let opened = before.1 != top.screen || before.0 != s.stack.count
            let env = self.env  // CLA-350: the seed closure reads this copy, not `self` while `s` changes
            s.armArtLoop(now: now, restarted: (opened && top.screen == .main) || s.mainArt != artBefore.5, seed: { env.random(1 << 30) })
        }
        // The bar for the playing track comes and goes, so keep the selection in the rows that show.
        if top.screen.isList { top.off = clamp(top.off, top.sel - s.shownRows + 1, top.sel) }
        // Card BA: one first-time hint at a time, after setup, with no toast. A hint stops while its
        // screen does not show, and starts again later. Change 139: the MENU hint shows on a list
        // opened from the main menu, with no load or message; going deeper, it starts again on the
        // new list. Changes 176 and 177: the play/pause hint, then on a later visit the next hint,
        // show on Now Playing once a song has played 10 s.
        /// Card BA.2, change 238 (Jason OK 15:59 JST 11-12): the first-run hints as a queue. It
        /// starts when "You’re all set" goes on to the main menu after the first setup. One hint at
        /// a time: Play, then Next, then MENU. A press of its button ends a hint, also before it
        /// shows. Other input only hides it; it shows again after `tourRest` with no input, on its
        /// screen. A hint hidden `tourHideMax` times while its words showed is done. When all
        /// three are done, the tour and the BA hints end for good (CTO rule from BA.1).
        func tour() {
            let steps: Set<Hint> = [.tourPlay, .tourNext, .tourMenu]
            if !s.tourOn && before.1 == .yourMusic && top.screen == .main && s.setupDone && s.hintsDone.isDisjoint(with: steps) {
                s.tourOn = true; s.tourRestAt = now  // saved: once ever
            }
            // CLA-163, card CE.1: a tour that ended before the trial's step came goes on with it.
            if !s.tourOn && s.setupDone && s.hintsDone.isSuperset(of: steps)
                && s.tourSteps.contains(where: { !s.hintsDone.contains($0) }) {
                s.tourOn = true; s.tourRestAt = now
            }
            guard s.tourOn else { return }
            switch action {
            case .play: s.hintsDone.insert(.tourPlay)
            case .next, .prev: s.hintsDone.insert(.tourNext)
            case .menu where s.stack.count < before.0: s.hintsDone.insert(.tourMenu)  // MENU that went back
            case .menuBarClick where s.tourSteps.contains(.tourMenuBar): s.hintsDone.insert(.tourMenuBar)  // 388: any click
            case .deviceTurned(true) where s.tourSteps.contains(.tourTurn): s.hintsDone.insert(.tourTurn)  // the first ⌘ turn
            default: break
            }
            if s.isPlaying { s.hintsDone.insert(.tourPlay) }  // the music started another way
            switch action {
            // CE.1: a click on the menu bar icon and a ⌘ turn are input too (mock), so the next
            // hint waits 3 s after them: the menu bar hint does not glow the moment a turn ends it.
            case .wheel, .select, .menu, .play, .next, .prev, .toggleShuffle, .cycleRepeat, .menuBarClick, .deviceTurned,
                .searchType, .searchDelete:
                if let hint = tourShown, !s.hintsDone.contains(hint) {
                    let n = s.tourHides[hint, default: 0] + 1
                    s.tourHides[hint] = n
                    if n >= AppState.tourHideMax { s.hintsDone.insert(hint) }
                }
                s.tourRestAt = now
            default: break
            }
            guard let step = s.tour else {
                s.tourOn = false
                s.hintsDone.formUnion([.menu, .playPause, .next])
                if s.hint?.isTour == true { endHint(done: false) }
                return
            }
            // A tour tip has no time-out, so a toast that waits for it (offline, Spotify closed)
            // would never show. The tip gives way, and it comes back after the toast.
            if !s.heldToast.isEmpty && s.hint?.isTour == true { endHint(done: false) }
            let shown: Hint? = s.tourPlace && now >= s.tourShowAt ? step : nil
            guard shown != s.hint else { return }
            if shown == nil { return endHint(done: false) }
            if s.hint == nil && !s.toast.isEmpty { return }  // a status toast goes first
            s.hint = shown; s.hintAt = now; s.hintTip = !s.glowsFirst(shown)
        }
        if case .reset = action {} else { tour() }
        if case .reset = action {} else {
            if !playHintDone && s.hintsDone.contains(.playPause) { s.hintPlaySeq = s.navSeq }
            func playing() -> Bool {
                top.screen == .now && s.current != nil && s.isPlaying && s.nowMode == .volume && s.overlayUntil <= now
            }
            func fits(_ hint: Hint) -> Bool {
                guard s.setupDone, s.signedIn, s.stack.first?.screen == .main, !s.hintsDone.contains(hint) else { return false }
                switch hint {
                // Not over the beta warning (card BI v2): its own rows say what to do.
                case .menu: return s.stack.count > 1 && top.screen.isList && !top.loading && !top.error
                    && top.screen != .betaSoon && top.screen != .betaNew
                // On Now Playing, only while a song plays and that row shows the time bar: the tip
                // takes its place, and the volume bar, a scrub or a setting needs that row.
                case .playPause: return playing()
                case .next: return playing() && s.hintsDone.contains(.playPause) && s.navSeq != s.hintPlaySeq
                case .tourPlay, .tourNext, .tourMenu, .tourMenuBar, .tourTurn: return false  // see `tour()`
                }
            }
            if s.tour != nil {  // the tour shows its own hints
            } else if let hint = s.hint, !fits(hint) {
                endHint(done: false)
            } else if s.hint == .menu && (s.stack.count, top.screen) != (before.0, before.1) {
                s.hintAt = now; s.hintTip = false
            }
            let played = s.t >= AppState.hintPlayTime
            if s.tour == nil && s.hint == nil && s.toast.isEmpty, let hint = Hint.allCases.first(where: { fits($0) && ($0 == .menu || played) }) {
                s.hint = hint; s.hintAt = now; s.hintTip = false
            }
        }
        return fx
    }
}

// CLA-347: the empty Now Playing's parts of the reducer, in their own functions. With them
// inline, `reduceAction`'s debug stack frame passed the 512 KB of a macOS test thread (signal 10
// on #923, as CLA-187 and CLA-306).

/// CLA-347: Play or Shuffle Songs found no song in the list. The words are Designer 2's and
/// Jason's call; "No songs" for now (the empty list's built title).
private let emptyStart = "No songs"

/// CLA-347: the read of the empty Now Playing ended. When no song started (the read failed, or
/// the list has no song to play), it goes back to where Play was pressed. Returns the built toast.
@inline(never) func leaveNowLoading(_ s: inout AppState, _ token: Int, ok: Bool, offline: String, missing: String) -> String? {
    guard let list = s.top.screen.nowLoadingList, s.top.token == token else { return nil }
    s.shuffleToken = nil
    s.stack.removeLast()
    if s.offline { return offline }
    if !ok { return "Can’t reach \(s.words.service)" }
    return s.tracks(in: list).isEmpty ? emptyStart : missing
}

/// CLA-347: while the empty Now Playing waits for its song, only MENU acts (and hold MENU, which
/// goes home). The lock card's keys act on the song that plays, as built.
@inline(never) private func nowLoadingIgnores(_ s: AppState, _ action: Action) -> Bool {
    guard s.top.screen.nowLoadingList != nil else { return false }
    switch action {
    case .wheel, .select, .play, .next, .prev, .holdCenter, .toggleShuffle, .cycleRepeat: return true
    default: return false
    }
}

/// CLA-347: the token of the read of the empty Now Playing on top, or nil.
@inline(never) private func nowLoadingToken(_ s: AppState) -> Int? {
    s.top.screen.nowLoadingList != nil && s.top.loading ? s.top.token : nil
}

/// CLA-347: the song of the empty Now Playing came, and Now Playing took its place: the same
/// screen fills in, with no slide.
@inline(never) private func nowPlayingFilledIn(_ s: AppState, _ action: Action, _ arriving: Int?, _ count: Int) -> Bool {
    guard case .tracksLoaded(let token, _, _) = action, token == arriving else { return false }
    return s.top.screen == .now && s.stack.count == count
}

/// CLA-306: a tap on the middle Cover Flow cover becomes `.select`: it opens the song panel.
/// Any other input ends a drag or a coast where the strip is. Its own function, so `reduce`'s
/// debug stack frame does not grow (CLA-187: macOS test threads have 512 KB).
@inline(never) private func flowFirst(_ s: inout AppState, _ action: Action) -> Action {
    if case .flowTap(let index) = action, s.flowTakes, index == s.top.sel, !s.flowCaught {
        s.flowGesture = nil
        return .select
    }
    if s.flowGesture != nil && action.isUserInput && !action.isFlow { s.flowGesture = nil }
    return action
}

// CLA-183: Search's parts of the reducer, in their own functions. `reduceAction` is very large,
// and its stack frame in a debug build is near the 512 KB of a macOS test thread.

/// A key on Search. A typed key or Delete clears the selection, as the try page does.
func searchKey(_ s: inout AppState, _ action: Action) {
    guard s.top.screen == .search else { return }
    switch action {
    case .searchType(let c):
        guard Search.types(c), s.searchQuery.count < Search.maxQuery else { return }
        s.searchQuery.append(c)
    case .searchDelete:
        guard !s.searchQuery.isEmpty else { return }
        s.searchQuery.removeLast()
    default: return
    }
    s.searchPicked = false; s.top.sel = 0; s.top.off = 0  // new results: none selected
}

/// What Search's results depend on, before an action.
private struct SearchInputs {
    let query: String, library: [Playlist], artists: [Playlist], loadedTracks: Set<String>, open: Bool
    init(_ s: AppState) {
        query = s.searchQuery; library = s.library; artists = s.artists; loadedTracks = s.loadedTracks
        open = s.stack.contains { $0.screen == .search }
    }
}

/// The one place where Search's results follow the query and the library data, while Search
/// is open. The index is made when Search opens and when library data arrives; each key only
/// asks it. A selection past the new end moves to the last row. Leaving Search clears it.
private func searchAfter(_ s: inout AppState, _ before: SearchInputs, now: Double) {
    guard s.stack.contains(where: { $0.screen == .search }) else {
        if before.open {
            s.searchResults = []; s.searchQuery = ""; s.searchPicked = false; s.searchIndex = nil
            s.searchBox.value.stale = false  // no `.tick` for a closed Search
        }
        return
    }
    // CTO on #457: the quiet reads bring new data often, so the index is made again at most
    // once a `Search.rebuildWait`. A later change waits for the next action or `.tick`
    // (`AppState.searchIndexDue`). Opening Search makes it at once.
    if before.library != s.library || before.artists != s.artists || before.loadedTracks != s.loadedTracks {
        s.searchBox.value.stale = true
    }
    let rebuild = !before.open || s.searchIndex == nil || s.searchIndexDue(at: now)
    if rebuild {
        s.searchIndex = Search.Index(s)
        s.searchBox.value.builtAt = now; s.searchBox.value.stale = false
    }
    guard rebuild || before.query != s.searchQuery, let index = s.searchIndex else { return }
    let old = s.searchResults
    s.searchResults = index.results(s.searchQuery)
    for f in s.stack.indices where s.stack[f].screen == .search {
        // New data under the same query: the selected row stays on its result when it is still
        // there, also when rows come in above it.
        if s.searchPicked, before.query == s.searchQuery, old.indices.contains(s.stack[f].sel),
            let i = s.searchResults.firstIndex(of: old[s.stack[f].sel]) {
            s.stack[f].sel = i
        }
        s.stack[f].sel = min(s.stack[f].sel, max(s.searchResults.count - 1, 0))
        s.stack[f].off = min(s.stack[f].off, s.stack[f].sel)
    }
    if s.searchResults.isEmpty { s.searchPicked = false }
}

/// CLA-202 (Jason 19:46 JST 12-12, `Features.readAhead`, the phone): after launch, the main
/// lists are read quietly, one at a time (CLA-247: Albums and the playlist list together when
/// Cover Flow shows the playlists), so their first open shows rows at once: Albums, Songs
/// (the merged list with the Songs setting All; CLA-335: it reads together with Albums), the
/// playlist list, the artists. Not each
/// playlist's songs. Each read uses the quiet read path that Search uses (`refreshPlaylists`,
/// `refreshArtists`, `readArtTracks`), with no loading look and no toast; its answer goes in like
/// that path's answer. It waits for setup, the sign-in, the main menu's first screen and the
/// network, and for any other read of the library (a cover read, a quiet reread, Search's read
/// or an open the person started), so it never slows them. A read that fails is skipped: the
/// normal first open still loads the list.
private func readAheads(_ s: inout AppState) -> [Effect] {
    guard s.features.readAhead else { return [] }
    let playlists = AppState.readKey(.playlists), artists = AppState.artistsKey
    func inFlight(_ key: String) -> Bool {
        key == playlists || key == artists ? s.refreshing.contains(key) : s.artReads[key] != nil
    }
    func isRead(_ key: String) -> Bool {
        switch key {
        case playlists: s.playlistsLoaded
        case artists: s.artistsLoaded
        default: s.loadedTracks.contains(key)
        }
    }
    if let key = s.readAheadBox.value.reading, !inFlight(key) {
        s.readAheadBox.value.reading = nil
        if !isRead(key) { s.readAheadBox.value.skipped.insert(key) }
    }
    if let key = s.readAheadBox.value.alongside, !inFlight(key) {  // CLA-335: the launch All read
        s.readAheadBox.value.alongside = nil
        if !isRead(key) { s.readAheadBox.value.skipped.insert(key) }
    }
    guard s.readAheadBox.value.reading == nil, s.setupDone, s.signedIn, !s.offline, s.words.libraryRows,
        s.stack.first?.screen == .main, s.searchBox.value.reading == nil, s.artReads.isEmpty, s.refreshing.isEmpty,
        !s.stack.contains(where: \.loading) else { return [] }
    // CLA-247: when Cover Flow shows the playlists, their list reads before the big Songs read,
    // so a Cover Flow opened soon after launch does not get them late and move by itself.
    let early = s.words.coverFlowPlaylists && s.coverFlowShows == .all
    let keys = early ? [s.albumsList, playlists, s.shuffleTarget, artists] : [s.albumsList, s.shuffleTarget, playlists, artists]
    guard let key = keys.first(where: { !isRead($0) && !s.readAheadBox.value.skipped.contains($0) }) else { return [] }
    s.readAheadBox.value.reading = key
    switch key {
    case playlists:
        s.refreshing.insert(key)
        return [.refreshPlaylists]
    case artists:
        s.refreshing.insert(key)
        return [.refreshArtists]
    default:
        s.artTok += 1; s.artReads[key] = s.artTok
        var fx: [Effect] = [.readArtTracks(token: s.artTok, playlist: key)]
        // CLA-335 (Jason "Ok" 12-15, D): with the Library setting All, the All list reads together
        // with Albums at launch, not after it, so a Cover Flow opened soon after launch gets its
        // outside albums (CLA-250) before it shows. Its own turn later finds it read.
        let all = Playlist.allSongsID
        if key == s.albumsList, s.albumsHaveAll, !isRead(all), !inFlight(all), !s.readAheadBox.value.skipped.contains(all) {
            s.artTok += 1; s.artReads[all] = s.artTok
            s.readAheadBox.value.alongside = all
            fx.append(.readArtTracks(token: s.artTok, playlist: all))
        }
        // CLA-247 (build 36): when Cover Flow shows the playlists, their list reads together with
        // Albums, not after it: the Albums read is one read per album and can take seconds. It is
        // not the read-ahead's `reading` key, so a failed list is tried once more in its turn.
        guard early, key == s.albumsList, !isRead(playlists), !inFlight(playlists),
            !s.readAheadBox.value.skipped.contains(playlists) else { return fx }
        s.refreshing.insert(playlists)
        fx.insert(.refreshPlaylists, at: 1)
        return fx
    }
}

/// CLA-183: while Search is open, the lists it finds songs in are read quietly, one at a time,
/// with no spinner: first the albums list, then the playlist list, then the artists, then each
/// playlist that is not read yet, in row order. Each read uses a path that already exists, and its answer goes in like that path's answer, so the results
/// follow it. A read that fails is not tried again while Search stays open. Leaving Search
/// starts no new read; one in flight still lands. A sign-out or a service switch clears
/// `artReads` and `refreshing`, so an old answer is dropped there and the next read starts on the new library.
private func searchReads(_ s: inout AppState) -> [Effect] {
    let playlists = AppState.readKey(.playlists), artists = AppState.artistsKey
    func inFlight(_ key: String) -> Bool {
        key == playlists || key == artists ? s.refreshing.contains(key) : s.artReads[key] != nil
    }
    func isRead(_ key: String) -> Bool {
        switch key {
        case playlists: s.playlistsLoaded
        case artists: s.artistsLoaded
        default: s.loadedTracks.contains(key)
        }
    }
    // The last read is done: a list it did not fill is skipped until Search opens again.
    if let key = s.searchBox.value.reading, !inFlight(key) {
        s.searchBox.value.reading = nil
        if !isRead(key) { s.searchBox.value.skipped.insert(key) }
    }
    guard s.stack.contains(where: { $0.screen == .search }) else {
        if !s.searchBox.value.skipped.isEmpty { s.searchBox.value.skipped = [] }
        return []
    }
    // One read at a time: none starts while any other read of the library runs (a cover read,
    // a quiet reread, or an open, which also covers a list that the person opened).
    guard s.searchBox.value.reading == nil, s.signedIn, !s.offline, s.artReads.isEmpty, s.refreshing.isEmpty,
        !s.stack.contains(where: \.loading) else { return [] }
    var keys = [s.albumsList, playlists, artists]  // CLA-195: Spotify's artists come from Liked Songs
    keys += s.library.lazy.filter { !Playlist.isHidden($0.id) }.map(\.id)
    guard let key = keys.first(where: { !isRead($0) && !s.searchBox.value.skipped.contains($0) }) else { return [] }
    s.searchBox.value.reading = key
    switch key {
    case playlists:
        s.refreshing.insert(key)
        return [.refreshPlaylists]
    case artists:
        s.refreshing.insert(key)
        return [.refreshArtists]
    default:
        s.artTok += 1; s.artReads[key] = s.artTok
        return [.readArtTracks(token: s.artTok, playlist: key)]
    }
}
