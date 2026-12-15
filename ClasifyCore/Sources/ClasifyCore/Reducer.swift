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

/// CLA-350: one run of the reducer for one action. The helpers and the action groups that
/// were nested functions in one 2,394-line `reduceAction` are its `mutating` methods, with the
/// same text: each has its own stack frame, and Swift checks every access to `s` at compile
/// time. `reduce` gives it the state and takes the state back.
/// CLA-350: the state a `ReducerRun` holds before `reduce` swaps the real state in.
private let runStart = AppState()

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
    /// Ends the top frame's load. A pending shuffle starts when the load worked.
    mutating func finishLoad(_ token: Int, ok: Bool) {
        top.loading = false
        top.error = s.offline || !ok
        if ok { top.failStatus = nil }  // CLA-190 (Codex on #481): a read that worked has no number
        if top.screen == .coverFlow && !top.error { placeCoverFlow() }
        // CLA-257: the panel that a cover tap opened selects the playing song when it is there.
        if let wait = s.panelSong, top.screen == .albumPanel(album: wait.album) {
            s.panelSong = nil
            if !top.error, let row = s.panelRow(of: wait.song, in: wait.album) {
                top.sel = row
                top.off = max(row - s.shownRows + 1, 0)
            }
        }
        if s.shuffleToken == token && !top.error {
            s.shuffleToken = nil
            // Now Playing takes the loading frame Shuffle Songs opened, as a list start does, so
            // MENU goes back to the main menu. An empty list, or one with only missing songs, stays.
            let list = top.screen.songList ?? top.screen.nowLoadingList ?? s.shuffleTarget  // the list this frame read (CLA-223)
            if s.shuffleTakesFrame && s.tracks(in: list).contains(where: { !$0.missing }) { s.stack.removeLast() }
            shuffle(list)
        }
        // CLA-347: the empty Now Playing whose read failed, or had no song to play, goes back
        // to where Play was pressed, with a built toast. Nothing plays.
        if let msg = leaveNowLoading(&s, token, ok: ok, offline: offlineStart, missing: missingFile) { toast(msg) }
        if s.startToken == token && !top.error {  // CLA-173: a list start waited for this read
            s.startToken = nil
            // Now Playing takes the loading frame's place, so MENU goes back to the row. An
            // empty list stays on screen: there is nothing to play. So does a list with only
            // missing songs (card CR): its gray rows show.
            if s.tracks(in: s.startList).contains(where: { !$0.missing }) { s.stack.removeLast(); startList(s.startList) }
        }
    }
    mutating func loadTrack(_ id: String, autoplay: Bool) {
        s.playGen += 1
        fx.append(.load(trackID: id, context: s.current?.playlist, autoplay: autoplay, generation: s.playGen))
    }
    mutating func seek(_ t: Double) {  // callbacks from before the seek go stale
        if s.resumePick != nil { return }  // CLA-331: not loaded; Play starts it at `s.t`
        s.failedPick = nil  // a seek (or Prev's restart) acts on the song on screen
        s.playGen += 1
        (s.seekTarget, s.seekAt, s.seekGen, s.seekTrack) = (t, now, s.playGen, s.current?.track)
        fx.append(.seek(t, generation: s.playGen))
    }
    mutating func skip(_ forward: Bool) { s.failedPick = nil; s.audioReportAhead = nil; s.playGen += 1; fx.append(forward ? .next(generation: s.playGen) : .prev(generation: s.playGen)) }  // and from before the skip
    mutating func play(_ pl: String, _ id: String) {
        if s.payGated { return payWall(resume: TrackRef(playlist: pl, track: id)) }  // paid flow: a new pick after the free songs
        s.failedPick = nil
        if !s.loadPending { s.beforeLoad = s.current.map { BeforeLoad(current: $0, t: s.t, isPlaying: s.isPlaying) } }
        s.loadPending = true
        if s.current == nil { shiftMainSelection(by: 1) }
        s.audioReportAhead = nil  // CLA-318, Codex on #865: a kept report is for the next song only, not for a pick
        s.current = TrackRef(playlist: pl, track: id)
        s.t = 0; s.isPlaying = true; s.nowMode = .volume
        s.stack.append(Frame(screen: .now))
        fx.append(.setShuffle(s.shuffle)); fx.append(.setRepeat(s.repeatMode))
        loadTrack(id, autoplay: true)
    }
    /// Library sync fix B: Play after a failed Apple Music pick loads that pick again, with its
    /// list, on the screen that is open. If it fails again, `beforeLoad` shows the old song again.
    mutating func playFailedPick(_ pick: TrackRef) {
        if s.payGated { return payWall(resume: pick) }
        s.failedPick = nil
        s.beforeLoad = s.current.map { BeforeLoad(current: $0, t: s.t, isPlaying: s.isPlaying) }
        s.loadPending = true
        s.audioReportAhead = nil  // CLA-318: as in `play`
        s.current = pick
        s.t = 0; s.isPlaying = true
        loadTrack(pick.track, autoplay: true)
    }
    /// CLA-331: Play on the last run's song: it loads now, with its list, at its place. The
    /// pay gate comes first, as for any Play.
    mutating func playResumePick(_ pick: TrackRef) {
        if s.payGated { return payWall(resume: pick) }
        s.resumeBox.value.pick = nil
        s.resumeBox.value.started = pick  // a failed load gives it back (`.loadFailed`)
        s.failedPick = nil
        s.beforeLoad = nil
        s.loadPending = true
        s.isPlaying = true
        fx.append(.setShuffle(s.shuffle)); fx.append(.setRepeat(s.repeatMode))
        s.playGen += 1
        // At the place in the load itself: a seek after it would let the song's start sound first.
        fx.append(.loadAt(trackID: pick.track, context: pick.playlist.isEmpty ? nil : pick.playlist,
                          at: s.t > 0 ? s.t : nil, generation: s.playGen))
    }
    /// Reads a list again in the background when its read is older than `staleAfter`.
    /// Only a screen opening, `.activated` and `.libraryStale` call this, so a wheel turn never starts a read.
    mutating func refreshIfStale(_ screen: Screen, after limit: Double = staleAfter) {
        if screen == .artists {
            // Library sync fix D: an old copy of the artists reads again (it was once a session,
            // card BN). On This Mac's artists follow its main-menu reread.
            let key = AppState.artistsKey
            guard s.service != .local, s.artistsLoaded, !s.offline, now - (s.readAt[key] ?? 0) >= limit, !s.refreshing.contains(key) else { return }
            s.refreshing.insert(key)
            return fx.append(.refreshArtists)
        }
        let key = s.readKey(screen)
        guard !s.offline, now - (s.readAt[key] ?? 0) >= limit, !s.refreshing.contains(key) else { return }
        s.refreshing.insert(key)
        fx.append(key.isEmpty ? .refreshPlaylists : .refreshTracks(playlist: key))
    }
    /// CLA-274 (Codex on #794): a read that ran when the library changed ended. Its answer is
    /// shown, but it does not count as fresh: the list reads again now when it is on screen,
    /// else when it opens.
    mutating func readAgainIfOld(_ key: String) {
        guard s.staleReads.remove(key) != nil else { return }
        s.readAt[key] = nil
        refreshShown()
    }
    /// Reads the song list on screen and the playlist list again, when they were read before.
    mutating func refreshShown() {
        guard s.signedIn else { return }
        let songs = !s.readKey(top.screen).isEmpty  // a song list or Albums
        if songs, s.isLoaded(top.screen) { refreshIfStale(top.screen, after: activationStaleAfter) }
        if s.playlistsLoaded { refreshIfStale(.playlists, after: activationStaleAfter) }
    }
    /// After new rows came in, each frame on `screen` keeps its selected row by ID. A row that
    /// left keeps the index, clamped. The scroll offset moves with the selection.
    mutating func keepSelection(on screen: Screen, old: [Row]) {
        for f in s.stack.indices where s.stack[f].screen == screen {
            let new = s.rows(for: s.stack[f])
            var frame = s.stack[f]
            let picked = old.indices.contains(frame.sel) ? new.firstIndex(of: old[frame.sel]) : nil
            let sel = picked ?? clamp(frame.sel, 0, max(new.count - 1, 0))
            frame.off = clamp(frame.off + sel - frame.sel, max(0, sel - s.shownRows + 1), sel)
            frame.sel = sel
            s.stack[f] = frame
        }
    }
    mutating func keepExtra(_ track: Track) {
        s.extraTracks.removeAll { $0.id == track.id }
        s.extraTracks.append(track)
        if s.extraTracks.count > extraTrackLimit { s.extraTracks.removeFirst(s.extraTracks.count - extraTrackLimit) }
    }
    /// Puts the playlist list in, and keeps the lists that are not playlists (Liked Songs, the
    /// library, Songs, artists, albums) and the tracks already read for playlists still there.
    mutating func setPlaylists(_ playlists: [Playlist]) {
        let read = Dictionary(s.library.map { ($0.id, $0.tracks) }, uniquingKeysWith: { a, _ in a })
        let hidden = s.library.filter { Playlist.isHidden($0.id) && !Album.isID($0.id) }
        let albums = s.library.filter { Album.isID($0.id) }
        let kept = Set(playlists.map(\.id) + hidden.map(\.id) + albums.map(\.id)).union([Playlist.likedSongsID, Playlist.libraryID])
        // The playing playlist is gone: keep the playing track's details for Now Playing.
        if let ref = s.current, !Album.isID(ref.playlist), !kept.contains(ref.playlist), let track = s.track(ref) { keepExtra(track) }
        s.loadedTracks = s.loadedTracks.intersection(kept)
        s.library = hidden + playlists.map {
            var p = $0
            if s.loadedTracks.contains(p.id) { p.tracks = read[p.id] ?? [] }
            return p
        } + albums
        s.playlistsLoaded = true
        s.readAt[AppState.readKey(.playlists)] = now
    }
    /// A current track from outside our copy of the list, such as Spotify's autoplay: read its
    /// details once. A read in flight or a failed read is not started again.
    mutating func readIfUnknown(_ id: String) {
        // CLA-223: an Apple Music song too: the queue of the merged Songs list can hold a song
        // that the list on screen lacks (a playlist read that failed there).
        let song = id.hasPrefix("spotify:track:") || id.hasPrefix("applemusic:song:")
        guard let ref = s.current, s.track(ref) == nil, song, !s.trackReads.contains(id) else { return }
        s.trackReads.insert(id); s.readsPending[id] = now
        fx.append(.readTrack(id))
    }
    /// The Now Playing row comes onto the main menu (`by` 1) or leaves it (-1). Each main menu
    /// frame keeps the row it had selected, so MENU comes back to the row the user picked.
    mutating func shiftMainSelection(by d: Int) {
        for f in s.stack.indices where s.stack[f].screen == .main {
            s.stack[f].sel = max(0, s.stack[f].sel + d)
        }
    }
    mutating func stop() {
        if s.current != nil { fx.append(.stop) }
        s.isPlaying = false; s.current = nil; s.t = 0; s.beforeLoad = nil; s.loadPending = false; s.failedPick = nil
        s.resumeBox.value.pick = nil  // CLA-331
    }
    /// The first library read ended setup. Card AY, change 140: "You’re all set" for a beat,
    /// then the main menu.
    mutating func endFirstRead() {
        s.setupDone = true
        s.beatUntil = now + AppState.allSetTime(songs: s.firstReadSongs)
    }
    /// Liked Songs is read and "Getting your music" waited for the playlist names (change 191,
    /// CLA-74): the read worked, also if offline since.
    mutating func endHeldRead() {
        s.namesHold = 0
        guard top.screen == .yourMusic && top.loading else { return }
        top.loading = false; top.error = false; top.failStatus = nil  // CLA-190: the read worked
        endFirstRead()
    }
    /// Change 191: holds "Getting your music" until the last playlist name has shown. False
    /// when every name has shown already, or there are none.
    mutating func holdForNames() -> Bool {
        let n = s.firstReadNames.count
        let shown = s.namesAt + AppState.namesEnd(names: n, songs: s.firstReadSongs, late: s.namesLate)
        guard n > 0 && now < shown else { return false }
        s.namesHold = shown
        return true
    }
    /// Card BW: one request to the activation server; its answer comes back as `.activation`.
    /// CLA-146: one check at a time. A check while one is on its way sends nothing; a press
    /// then takes that answer as its own, so no connection still shows 327.
    mutating func askActivation(_ effect: (Int) -> Effect, pressed: Bool, check: Bool = true) {
        if check && s.activateAsking(at: now) {
            if pressed { s.activatePressed = s.activateAsked }
            return  // a due timer check stays due until the answer comes
        }
        nextActivateCheck()
        s.activateRequest += 1
        if pressed { s.activatePressed = s.activateRequest }
        s.activateAsked = s.activateRequest; s.activateAskedAt = now
        fx.append(effect(s.activateRequest))
    }
    /// CLA-146: the next timer check, by `activateCheckDelay`; none after the 3 minutes.
    mutating func nextActivateCheck() {
        guard s.activateStopAt > 0 else { return }
        let elapsed = now - (s.activateStopAt - activateChecksFor)
        s.activateCheckAt = activateCheckDelay(elapsed: elapsed).map { now + $0 } ?? s.activateStopAt
    }
    mutating func startActivateChecks() { s.activateStopAt = now + activateChecksFor; nextActivateCheck() }
    /// Card BW: the page opens (320). The checks run for 3 minutes from now (CLA-146).
    mutating func openActivatePage() {
        pageIsOpen()
        s.activatePressed = s.activateRequest  // a page that cannot open shows 327
        fx.append(.openActivatePage(request: s.activateRequest))
    }
    /// 320: the browser shows the activate page, from "Open browser" or from the login (CLA-143).
    mutating func pageIsOpen() {
        s.activateRequest += 1; s.activateAsked = 0  // an answer to the flow before is dropped
        s.activateFlow += 1
        let step = s.activateStep
        if case .waiting(_, let mail) = s.activation { s.activateOpenMail = mail } else { s.activateOpenMail = 0 }
        startActivateChecks()
        showActivateStep(since: step)
    }
    /// The browser login with the current `authAttempt`. CLA-143: on a Mac that still has to
    /// activate, a Spotify login carries the activate page.
    mutating func logIn() {
        s.activateHandOver = false
        fx.append(s.activateGated && s.service == .spotify ? .logInActivating(token: s.authAttempt) : .logIn(token: s.authAttempt))
    }
    /// Card BW, 320 and 321: "Cancel" and MENU go back to 319 and stop the checks.
    mutating func cancelActivate() {
        let step = s.activateStep
        s.activateOpenMail = nil; s.activation = .locked; s.activateStopAt = 0
        showActivateStep(since: step)
        s.activateRequest += 1; s.activateAsked = 0  // an answer still on its way is dropped
        s.activateFlow += 1  // and a page URL still on its way
    }
    /// Card BW: the 1.5 s beat on 323, the timer checks, and their end after 3 minutes (322).
    mutating func activateTick() {
        if s.activatedAt > 0 {
            if now >= s.activatedAt + activateBeat { s.activatedAt = 0; setupNext() }
        } else if s.activateStopAt > 0 && now >= s.activateStopAt {
            let step = s.activateStep
            s.activateStopAt = 0
            showActivateStep(since: step)
        } else if s.activateStopAt > 0 && now >= s.activateCheckAt {
            askActivation(Effect.checkActivation, pressed: false)
        }
    }
    /// Card BW: a new Activate screen starts on its first row.
    mutating func showActivateStep(since before: ActivateStep) {
        if top.screen == .activate && s.activateStep != before { s.stack[s.stack.count - 1].sel = 0; s.stack[s.stack.count - 1].off = 0 }
    }
    /// The next setup step after the login: the Spotify app screen if Spotify needs the app and
    /// it is missing, else the first library read, else the main menu. Apple Music does not need it.
    mutating func setupNext() {
        if s.spotifyApp == false && s.service == .spotify { s.stack = [Frame(screen: .spotifyApp)]; return }
        // CLA-128: Activate comes before Your Music (CLA-156: always). CLA-140: also after
        // setup (a login after a lock), and by the remembered flag, so a "no connection" answer
        // does not hold an activated Mac.
        if s.activateGated {
            s.stack = [Frame(screen: .activate)]
            // CLA-143, card BY: the login page took the tab on to the email page, so 320, not 319.
            if s.activateHandOver { s.activateHandOver = false; pageIsOpen() }
            return
        }
        guard !s.setupDone else {
            s.stack = [Frame(screen: .main)]
            // CLA-140: a launch that showed Activate first restores the stored login only now.
            if !s.signedIn && !s.restoring { restore() }
            return
        }
        s.tok += 1
        s.stack = [Frame(screen: .yourMusic, loading: true, token: s.tok)]
        fetch(.yourMusic)
        // Card AY, change 141: the small screen fills with the playlist names meanwhile.
        if s.playlistsLoaded {
            s.namesAt = now
        } else if s.refreshing.insert(AppState.readKey(.playlists)).inserted {
            s.namesAt = 0
            fx.append(.refreshPlaylists)
        }
    }
    /// `ask` false: the launch's restore, which must never show an access prompt (CLA-202: on a
    /// fresh iPhone, Apple's prompt came over Hello; it comes only after the Hello press).
    mutating func restore(ask: Bool = true) {
        s.authAttempt += 1; s.restoring = true
        fx.append(.restoreSession(token: s.authAttempt, ask: ask))
    }
    /// CLA-140: the launch check found that a remembered Mac is no longer active (turned off,
    /// moved out by a newer Mac, or a new mail flow). Playback stops and only Activate shows.
    mutating func lockToActivate(_ answer: Activation) {
        stop()
        // A restore still on its way is stale: its result must not replace Activate (Codex on
        // #325). After 323, setupNext() starts a new one.
        if s.restoring { s.restoring = false; s.authAttempt += 1 }
        if s.hint != nil { endHint(done: false) }
        s.beatUntil = 0; s.toast = ""; s.toastUntil = 0
        s.stack = [Frame(screen: .activate)]
        if case .waiting = answer { startActivateChecks() }  // 321, with its checks
    }
    /// Paid flow, screen B: the free songs are used up (or a paid Mac locked at launch).
    /// Playback stops and only the pay screen shows, as on Activate.
    /// Spec D: it opens over the screen that shows (an empty Now Playing closes first), so
    /// MENU goes back there and browsing stays free. `resume` plays after "It's yours.".
    mutating func payWall(resume: TrackRef?) {
        // Pay screen 2b (Jason 02:06 JST 12-08): the song shows on the screen; a copy, so a list
        // that loads again later does not change it. No song: the box.
        s.payTrack = resume.flatMap { s.track($0) }
        stop()
        if s.hint != nil { endHint(done: false) }
        s.toast = ""; s.toastUntil = 0
        if top.screen == .now && s.stack.count > 1 { s.stack.removeLast(); s.nowMode = .volume; s.overlayUntil = 0 }
        // CTO on #621: "A new version is out" stays on top, so "Get New Version" still works;
        // the pay screen waits under it and shows when the notice closes.
        if !s.stack.contains(where: { $0.screen == .pay }) {
            if top.screen == .betaNew { s.stack.insert(Frame(screen: .pay), at: s.stack.count - 1) } else { s.stack.append(Frame(screen: .pay)) }
        }
        s.payStep = .join; s.payResume = resume; s.payOpenedAt = now; s.paySignIn = false
        payAsk()  // the person may have paid in the browser after a Cancel
    }
    /// Paid flow: one status check, while this launch build is not joined. An `active` answer
    /// on the pay screen shows "It's yours."; elsewhere it only ends the song count.
    mutating func payAsk() {
        guard s.launchBuild, !s.activated, !s.signOutPending, now - s.activateAskedAt >= payAskGap else { return }
        askActivation(Effect.checkActivation, pressed: false)
    }
    /// Spec D: "Join myPod" opens the join page; the screen waits in place and checks.
    mutating func startJoin() {
        s.payFlow += 1
        s.payStep = .waiting; s.payWaitAt = now; s.payCheckAt = now + (payCheckDelay(elapsed: 0) ?? 0)
        // The Mac App Store version: Apple's purchase sheet, or the Restore line (row 1).
        if s.features.storePurchase {
            s.payNotFound = false
            fx.append(top.sel == AppState.payRestoreRow ? .restoreApp(flow: s.payFlow) : .buyApp(flow: s.payFlow))
            return
        }
        // Codex on #608: a sign-out the server did not hear yet goes first; the join page opens
        // after its answer (`.signedOutOfMyPod`), so a late sign-out cannot undo the join.
        if s.signOutPending {
            s.payJoinHeld = s.payFlow
            sendSignOut()
        } else {
            fx.append(.openJoinPage(flow: s.payFlow, signIn: s.paySignIn))
        }
    }
    /// Spec D: Cancel (center, click or MENU) goes back to "Join myPod" and stops the checks.
    mutating func cancelJoin() {
        s.payFlow += 1  // a page URL still on its way opens nothing
        s.payStep = .join; s.payOpenedAt = now
        // Codex on #604: a check still on its way stays the one check; its answer still counts
        // ("It's yours." on an `active`). Else the person may have paid just before the Cancel.
        payAsk()
    }
    /// MENU on the pay screen: back to the screen under it. The next song start asks again.
    mutating func closePay(restartRead: Bool = true) {
        s.stack.removeLast()
        s.payStep = .join; s.payResume = nil; s.paySignIn = false; s.payTrack = nil
        s.payFlow += 1  // Codex on #599: a join page URL still on its way opens nothing
        // Codex on #599: no start waits on a read under the pay screen (a list or Cover Flow):
        // the person closed it. A list read that ended under it was dropped, so it starts again.
        s.startToken = nil; s.shuffleToken = nil; s.startOnCovers = false
        if restartRead && top.loading {
            s.tok += 1; top.token = s.tok
            fetch(top.screen)
        }
        payAsk()
    }
    /// The pay screen's timer: the next status check, or the end of "It's yours.".
    mutating func payTick() {
        if s.payStep == .joined {
            guard now >= s.payJoinedAt + payJoinedBeat else { return }
            guard let resume = s.payResume else {
                // Sign in from Settings: the song that plays (or waits) shows, as after a pick.
                let signIn = s.paySignIn
                closePay()
                if signIn && s.current != nil { s.stack.append(Frame(screen: .now)) }
                return
            }
            // Codex on #599: Now Playing would cover a list still loading under the pay screen,
            // and its read would be dropped again. That list goes; MENU opens it again.
            closePay(restartRead: false)
            if top.loading && s.stack.count > 1 { s.stack.removeLast() }
            play(resume.playlist, resume.track)
        } else if s.payStep == .waiting && !s.features.storePurchase && now >= s.payCheckAt {  // the store: no server
            // The wait ends after `payWaitFor`: the page and the link are old, so Join starts over.
            guard let delay = payCheckDelay(elapsed: now - s.payWaitAt) else { return cancelJoin() }
            s.payCheckAt = min(now + delay, s.payWaitAt + payWaitFor)
            askActivation(Effect.checkActivation, pressed: false)
        }
    }
    /// The Mac App Store version: the unlock is owned. "It's yours." on the pay screen, as after a join.
    mutating func storeUnlocked() {
        s.activated = true
        if top.screen == .pay && s.payStep != .joined { s.payStep = .joined; s.payJoinedAt = now }
    }
    /// Paid flow: a paid Mac that the launch check finds locked (a refund). Its free count is
    /// filled, so no song plays free; a song that plays stops at the pay screen.
    mutating func lockToPay() {
        let fill = (s.freeSongs.count..<max(freeSongLimit, s.freeSongs.count)).map { "locked.\($0)" }
        // Codex on #608: a Mac that used its free songs before it paid gets one mark too, so its
        // pay screen asks it to join again (`payRejoin`).
        s.freeSongs += fill.isEmpty && !s.payRejoin ? ["locked.\(s.freeSongs.count)"] : fill
        if let ref = s.current { payWall(resume: ref) }
    }
    /// Paid flow: the use since the last report goes into the free time (at most
    /// `windowGapLimit`, as a sleep or a stuck report counts no more); the next part starts now.
    mutating func settleFreeTime() {
        if let at = s.freeShownAt, now > at {
            s.freeSeconds = min(s.freeSeconds + min(now - at, windowGapLimit), freeTimeLimit)
        }
        s.freeShownAt = s.freeTimeCounts ? now : nil
    }
    /// Paid flow (Jason 23:50 JST 12-07): MENU, or Cancel of a Sign in, on the pay screen. A
    /// locked Mac stays on it (back to "Join myPod"); else it closes, as built.
    mutating func leavePay() {
        guard s.payGated else { return closePay() }
        s.paySignIn = false
        if s.payStep == .waiting { cancelJoin() } else { payAsk() }  // the person may have paid in the browser
    }
    /// Paid flow: "Sign in" in Settings. The pay screen opens in its wait at once and the join
    /// page opens; the song does not stop. Cancel or MENU goes back to Settings.
    mutating func signInFromSettings() {
        s.stack.append(Frame(screen: .pay))
        s.payResume = nil; s.payOpenedAt = now; s.payTrack = nil
        s.paySignIn = true  // before `startJoin`: the page opens at its Sign in step
        startJoin()
    }
    /// Paid flow: "Sign out" (Jason 16:26 JST 12-07): out of myPod and of the music service.
    /// The free count is full, so the next song start shows the pay screen. The server hears
    /// it through `/v1/signout`; until it answers, the mark keeps this Mac not joined.
    mutating func signOutOfMyPod() {
        s.activated = false; s.signOutPending = true
        let fill = (s.freeSongs.count..<max(freeSongLimit, s.freeSongs.count)).map { "out.\($0)" }
        // CTO 12-08: a Mac that used its free songs before it joined gets one mark too, so its
        // pay screen asks it to join again (`payRejoin`), as in `lockToPay`.
        s.freeSongs += fill.isEmpty && !s.payRejoin ? ["out.\(s.freeSongs.count)"] : fill
        sendSignOut()
        logOut()
    }
    /// Paid flow: the `mypod://open` key goes to the server (`/v1/key`).
    mutating func claimKey(_ key: String) {
        s.signOutPending = false
        askActivation({ .claimKey(key: key, request: $0) }, pressed: false, check: false)
        s.payKeyAsked = s.activateRequest
    }
    /// Paid flow: one `/v1/signout` call at a time, so no second answer comes after a join
    /// that waited for the first (Codex on #609).
    mutating func sendSignOut() {
        guard !s.signOutInFlight else { return }
        s.signOutInFlight = true
        dropStatusAnswers()  // Codex on #608: a status asked before it (also the launch check) cannot undo it
        fx.append(.signOutOfMyPod)
    }
    /// Paid flow: a status answer to any request asked until now is dropped.
    mutating func dropStatusAnswers() {
        s.activateRequest += 1; s.activateAsked = 0
    }
    /// "Linked" on the Spotify App screen ended (card BB, change 174): back to where it was
    /// opened over, or on with setup.
    mutating func leaveSpotifyApp() {
        s.beatUntil = 0
        guard s.stack.count > 1 else { return setupNext() }
        s.stack.removeLast()
        // A load that failed under this screen left an empty Now Playing: back to its list.
        if top.screen == .now && s.current == nil && s.stack.count > 1 {
            s.stack.removeLast(); s.nowMode = .volume; s.overlayUntil = 0
        }
        // A read that ended under this screen was dropped, because its frame was not on top.
        if top.loading {
            s.tok += 1
            if s.shuffleToken == top.token { s.shuffleToken = s.tok }
            if s.startToken == top.token { s.startToken = s.tok }
            top.token = s.tok
            fetch(top.screen)
        }
    }
    /// "Log out" or MENU on the Premium screen: forget the stored login and go to the login
    /// screen with its normal words, with no toast (card AX, screen 135, as change 181).
    mutating func leavePremium() {
        s.restoring = false
        s.authAttempt += 1  // a "Check again" that still runs is stale
        logOut()
        s.premiumFound = false; s.premiumAt = 0
    }
    /// Signs out and forgets the login. Apple Music goes back to Pick Your Music, because
    /// Clasify cannot sign out the Mac's Apple account (card BM, change 263); On This Mac too.
    mutating func logOut() {
        // CLA-120: Log out can come while the stored login is checked at launch: its late
        // result is stale then.
        if s.restoring { s.restoring = false; s.authAttempt += 1 }
        signOut(); fx.append(.logOut)
        if s.service != .spotify {  // CLA-202: on the phone, back to Hello, whose press signs in
            s.stack = [s.features.serviceChoice ? pickMusic() : Frame(screen: s.promptScreen)]
            if top.screen == .hello { s.helloAt = now }
        }
    }
    /// Setup's color step: Pick Your Color, or on the phone (always black) what comes after it.
    mutating func colorStep() {
        if s.features.colorChoice { openSetupPick(.color) } else { afterColor() }
    }
    /// After the color: the music pick (card BM, 257), or with one service its login, whose
    /// prompt shows over this screen (CLA-202: Color, or Hello on the phone).
    mutating func afterColor() {
        if s.signedIn { setupNext() } else if s.features.serviceChoice { s.stack.append(pickMusic()) } else {
            s.authAttempt += 1
            s.stack[s.stack.count - 1].token = s.authAttempt
            logIn()
        }
    }
    /// A setup pick, Pick Your myPod or the color step (card AW), on the saved choice. The skin
    /// times its hint from `colorAt` and `colorTurnAt`.
    mutating func openSetupPick(_ screen: Screen) {
        s.stack = [Frame(screen: screen)]
        top.sel = screen == .pickBody ? DeviceBody.allCases.firstIndex(of: s.body) ?? 0 : s.shownBody.colors.firstIndex(of: s.color) ?? 0
        s.colorAt = now; s.colorTurnAt = 0
    }
    /// Pick Your Music, on the active service's row (card BM, change 257). When the Spotify app
    /// was not found (or not checked yet), Apple Music is the top row and is selected (CLA-103).
    mutating func pickMusic() -> Frame {
        s.appleMusicFirst = s.spotifyApp != true
        var frame = Frame(screen: .pickMusic)
        let row = Row.pickService(s.appleMusicFirst ? .appleMusic : s.service)
        frame.sel = s.rows(for: frame).firstIndex(of: row) ?? 0
        return frame
    }
    /// Goes straight to the login screen, with no toast (card AX, change 181).
    mutating func signOut() {
        stop()
        s.stack = [Frame(screen: .login)]; s.signedIn = false; s.sessionEnded = false  // the library belongs to that account
        s.library = []; s.playlistsLoaded = false; s.loadedTracks = []; s.artists = []; s.artistsLoaded = false
        s.extraTracks = []; s.trackReads = []; s.readsPending = [:]; s.heldWords = nil; s.readAt = [:]; s.refreshing = []; s.staleReads = []; s.artReads = [:]
        s.readAheadBox.value = ReadAheadState()  // the next account reads ahead again
        s.addsRunning = [:]  // CLA-320: an add of that account's session ends with no hold waiting on it
        s.coverFlowAlbum = nil; s.letterUntil = 0; s.coverFlowSteps = []
        s.toast = ""; s.toastUntil = 0  // an older toast must not cover the login words
        s.hint = nil; s.hintAt = 0; s.hintTip = false; s.heldToast = ""  // nor a toast that waited for a hint
        s.tourRestAt = now  // the tour queue stays for the next login (card BA.2)
        s.pendingService = nil
        s.startToken = nil; s.startOnCovers = false  // a late read must not fill the next account's library
        s.rememberedArt = []  // CLA-202: the last account's covers do not show for the next one
    }
    /// Makes `service` the active one. CLA-168: `volume` is the active service's volume; on
    /// Apple Music it is the Mac's output volume. Spotify's waits in `spotifyVolume` and comes
    /// back on the switch back. The Spotify player kept it too: only the active one gets volume.
    mutating func use(_ service: MusicService) {
        if s.service == .spotify && service != .spotify { s.spotifyVolume = s.volume }
        if s.service != .spotify && service == .spotify { s.volume = s.spotifyVolume }
        s.service = service
    }
    /// Card BM, change 260: leaving Settings with another service. The old one stops, its
    /// library leaves, and the new one logs in with its stored login: its main menu opens at
    /// the top, with nothing playing. With no stored login, its login screen shows (256).
    mutating func switchService(to service: MusicService) {
        signOut()
        s.controlLostAt = nil  // CLA-97: the old service's loss ends with no control_back; the new one counts its own
        use(service)
        fx.append(.setService(service))
        s.authAttempt += 1; s.restoring = true
        fx.append(.restoreSession(token: s.authAttempt))
    }
    /// Plays the list in shuffle, from a random song.
    mutating func shuffle(_ list: String) {
        let songs = s.tracks(in: list).filter { !$0.missing }  // card CR: never start on a missing file
        guard !songs.isEmpty else { return }
        s.shuffle = true  // before play, so the engine gets shuffle on with the load
        play(list, songs[env.random(songs.count)].id)
    }
    /// The Shuffle Songs row, and Play with nothing to resume (CLA-61; CLA-161, Jason 12:24 JST
    /// 11-20: Play does what Shuffle Songs does). The whole list shuffles from a random song,
    /// with Shuffle on: Songs on Apple Music, Liked Songs on Spotify. A list not read yet loads first.
    /// CLA-223: with the Songs setting All, the list is `Playlist.allSongsID`, which the `Library`
    /// builds from the songs and every playlist. It loads the same way, in one read.
    mutating func shuffleSongs() {
        if s.offline { return toast(offlineStart) }
        let list = s.shuffleTarget
        // While a list loads, open nothing more, so no frame is left loading under another.
        if top.loading {
            // The shuffle list that loads starts when it is read. A start already pending stays as it is.
            guard top.screen == .tracks(playlist: list), s.shuffleToken != top.token else { return }
            s.shuffleToken = top.token; s.startToken = nil
            s.shuffleTakesFrame = false  // the person opened this list: Now Playing opens over it
            return
        }
        if s.loadedTracks.contains(list) {
            shuffle(list)
        } else {  // not read yet: load, then shuffle
            // CLA-347: on the iPhone, Now Playing opens at once in its empty form while it reads.
            open(s.features.playOpensNow ? .nowLoading(list: list) : .tracks(playlist: list))
            s.shuffleToken = s.tok; s.startToken = nil; s.shuffleTakesFrame = true
        }
    }
    /// CLA-173: Play on a playlist or album row starts it on Now Playing, like the iPod. Now
    /// Playing opens over the row's own screen, so MENU goes back to the same row. A list not
    /// read yet shows its loading look while it reads, as Shuffle Songs does, and Now Playing
    /// then takes its place. An empty list opens. Cover Flow's covers: see `.play`.
    mutating func playList(_ id: String, on screen: Screen) {
        if s.offline { return toast(offlineStart) }
        if s.isLoaded(screen) && s.tracks(in: id).contains(where: { !$0.missing }) {  // card CR: else the gray rows show
            refreshIfStale(screen)  // as opening it would: an old copy reads again behind Now Playing
            return startList(id)
        }
        open(screen)
        if top.loading { s.startToken = top.token; s.startList = id; s.shuffleToken = nil }
    }
    /// Starts a read list as a song pick does: from its first song, or with Shuffle on from a
    /// random song, so the queue is the same as a pick in that list. An empty list plays nothing.
    mutating func startList(_ id: String) {
        let songs = s.tracks(in: id).filter { !$0.missing }  // card CR: never start on a missing file
        guard !songs.isEmpty else { return }
        play(id, songs[s.shuffle ? env.random(songs.count) : 0].id)
    }
    /// CLA-220: a new playlist list moves Cover Flow's covers; Cover Flow stays on the cover it showed.
    mutating func keepCoverFlow() {
        guard let i = s.stack.lastIndex(where: { $0.screen == .coverFlow }) else { return }
        let albums = s.coverFlowAlbums
        if let id = s.coverFlowAlbum, let sel = s.coverFlowIndex(of: id, in: albums) {
            s.stack[i].sel = sel
            s.coverFlowAlbum = albums[sel].id  // CLA-333: an ID that moved
        } else {
            s.stack[i].sel = min(s.stack[i].sel, max(albums.count - 1, 0))
        }
    }
    /// Cover Flow opens on the playing album, else on the album it showed last, else on the
    /// middle album (card AE).
    mutating func placeCoverFlow() {
        let albums = s.coverFlowAlbums
        let playing = s.current.flatMap { s.track($0)?.album?.id }
        func index(_ id: String?) -> Int? {
            guard let id else { return nil }
            return s.coverFlowIndex(of: id, in: albums)
        }
        // CLA-220: a playing playlist that Cover Flow shows comes first, as a playing album does.
        let list = s.current.map(\.playlist).flatMap { Album.isID($0) ? nil : $0 }
        top.sel = index(list) ?? index(playing) ?? index(s.coverFlowAlbum) ?? albums.count / 2
        top.off = 0
        if albums.indices.contains(top.sel) { s.coverFlowAlbum = albums[top.sel].id }
    }
    /// Moves Cover Flow by `d` albums, or by `d` letters while the big letter shows. A wheel
    /// step counts toward a fast spin; the ⏮ ⏭ buttons always move one album.
    mutating func moveCoverFlow(_ d: Int, wheel: Bool) {
        guard !top.loading, !top.error, d != 0 else { return }
        let albums = s.coverFlowAlbums
        guard !albums.isEmpty else { return }
        var sel = clamp(top.sel, 0, albums.count - 1)
        for _ in 0..<abs(d) {
            if wheel && s.letterUntil > 0 {
                sel = AppState.letterJump(from: sel, by: d.signum(), in: albums)
            } else {
                sel = clamp(sel + d.signum(), 0, albums.count - 1)
            }
            if wheel {
                s.coverFlowSteps = Array((s.coverFlowSteps + [now]).suffix(fastSpinSteps))
                let fast = s.coverFlowSteps.count == fastSpinSteps && now - s.coverFlowSteps[0] <= fastSpinTime
                if fast || s.letterUntil > 0 { s.letterUntil = now + letterTime }
            }
        }
        top.sel = sel
        s.coverFlowAlbum = albums[sel].id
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
    @inline(never) mutating func applyButtons() {
        /// Play/pause of the song that plays (Now Playing's ⏯, and the lock card's).
        func playPause() {
            if !s.isPlaying && s.offline { return toast("You’re offline right now") }
            if !s.isPlaying, let pick = s.resumePick { return playResumePick(pick) }  // CLA-331
            if !s.isPlaying, let pick = s.failedPick { return playFailedPick(pick) }
            s.failedPick = nil  // Pause: the user stays with the song on screen
            s.isPlaying.toggle()
            fx.append(s.isPlaying ? .resume : .pause)
        }
        /// ⏭ or ⏮ on the song that plays.
        func skipKey(_ forward: Bool) {
            guard s.current != nil else { return }
            // CLA-331: the last run's song is not loaded: ⏮ goes back to its start, ⏭ does nothing,
            // and neither starts it. Play does.
            if s.resumePick != nil { if !forward { s.t = 0 }; return }
            // Paid flow: the stopped song plays again after the unlock (⏮ too, as a Repeat One loop).
            if s.payGated { return payWall(resume: s.current) }
            if forward {
                if s.offline { return toast(offlineStart) }  // a skip offline would leave UI and player on different tracks
                skip(true)  // `current` follows when the engine reports `.trackChanged`
            } else if s.t > 3 { s.t = 0; seek(0) } else if s.offline { toast(offlineStart) } else { skip(false) }
        }
        switch action {
        case .menu:
            if top.screen == .now && s.nowMode != .volume { s.nowMode = .volume; s.overlayUntil = 0; return }
            // Not in the mockup: a closed browser tab would leave the login waiting forever.
            if top.screen == .auth { s.stack.removeLast(); fx.append(.cancelLogIn); return }
            if top.screen == .spotifyApp || top.screen == .accessOff { return }  // cards BB, BM: MENU does nothing
            if top.screen == .activate {  // card BW: like "Cancel" on 320 and 321, else nothing
                if s.activateStep == .browserOpen || s.activateStep == .checkMail { cancelActivate() }
                return
            }
            if top.screen == .premium { return leavePremium() }  // card AX: back to the login
            if top.screen == .color && !s.setupDone && s.bodyOn { return openSetupPick(.pickBody) }  // CLA-196
            if (top.screen == .color || top.screen == .pickBody) && !s.setupDone {
                // CLA-62 (Jason, 12:47 JST 11-10): back to Hello, which starts again. A color
                // that was turned to but not pressed is dropped; the saved one stays.
                s.stack = [Frame(screen: .hello)]; s.helloAt = now
                return
            }
            if s.stack.count < 2 { return }
            if top.screen == .settings, let service = s.pendingService {
                s.pendingService = nil
                if service != s.service { return switchService(to: service) }  // back on the old value: nothing happens
            }
            if top.screen == .coverFlow { s.letterUntil = 0; s.coverFlowSteps = [] }
            s.stack.removeLast(); s.nowMode = .volume
            // Change 213: back from Licenses (or Activation), the idle clock starts again from the pose it left.
            if top.screen == .about { s.aboutIdleAt = now }
            // Card BA, change 151: the first MENU press back toward the main menu ends the MENU
            // hint for good, also before it shows.
            if s.setupDone && s.stack.first?.screen == .main { s.hintsDone.insert(.menu) }

        case .searchType, .searchDelete: searchKey(&s, action)
        case .toggleShuffle: toggleShuffle()
        case .cycleRepeat: setRepeat(s.repeatMode.next)

        case .play:
            if s.setupDone { s.hintsDone.insert(.playPause) }  // card BA, change 176: any press ends that hint
            // The tour's Play starts Shuffle Songs on Now Playing, also when Spotify already had a
            // song when Clasify started (change 199, CLA-161).
            if s.tour == .tourPlay && top.screen == .main { return shuffleSongs() }
            // CLA-173: a playlist or album row, or Cover Flow's covers, start that list. A list
            // start that waits for its read stays as it is. Every other screen and row: as before.
            // CLA-199: an artist row starts that artist's songs, on Artists as on Search.
            if (top.loading && s.startToken == top.token) || s.startOnCovers { return }
            if top.screen == .coverFlow, !top.loading, s.coverFlowAlbums.indices.contains(top.sel) {
                let id = s.coverFlowAlbums[top.sel].id
                s.letterUntil = 0; s.coverFlowSteps = []  // as Select: MENU comes back with no letter
                // Now Playing opens over the covers. An empty album plays nothing and the covers stay.
                if s.offline { return toast(offlineStart) }
                if s.isLoaded(.albumPanel(album: id)) { refreshIfStale(.albumPanel(album: id)); return startList(id) }
                // Not read yet: the covers stay, with the album in the middle, while it reads.
                s.tok += 1
                s.startToken = s.tok; s.startList = id; s.startOnCovers = true; s.shuffleToken = nil
                return fetch(.albumPanel(album: id))
            }
            // CLA-183, card CS: on Search, Play plays the selected result; with none selected, nothing.
            if top.screen == .search && !s.searchPicked { return }
            if top.screen.isList, !top.loading, case let rows = s.rows(for: top), rows.indices.contains(top.sel) {
                switch rows[top.sel] {
                case .playlist(let id), .album(let id): return playList(id, on: .tracks(playlist: id))
                case .artist(let id):  // CLA-259: its popular songs with the Artists setting Popular
                    let list = s.artistList(id)
                    return playList(list, on: .tracks(playlist: list))
                case .foundSong(let id, let list): return s.offline ? toast(offlineStart) : play(list, id)
                default: break
                }
            }
            guard s.current != nil else {
                // CLA-61, CLA-161: nothing to resume, so Play does what Shuffle Songs does. Only on
                // the main screens: never during setup, at login, or on the Spotify App screen.
                guard s.signedIn, s.stack.first?.screen == .main, top.screen != .spotifyApp else { return }
                // CLA-338: the last run's song is on its way: it plays once found (`.resumeRead`),
                // or Shuffle Songs after `resumePlayWait`.
                if s.resumeWaiting != nil, !s.payGated, !s.offline {
                    // A read that failed runs no more until the network or the front comes back:
                    // Shuffle Songs at once, and the spot goes (CTO on #904).
                    guard !s.resumeBox.value.failed else { s.resumeBox.value.waiting = nil; return shuffleSongs() }
                    if !s.resumeBox.value.playOnRestore { s.resumeBox.value.playOnRestore = true; s.resumeBox.value.playAskedAt = now }
                    return
                }
                return shuffleSongs()
            }
            playPause()

        case .next:
            if s.setupDone { s.hintsDone.insert(.next) }  // card BA, change 177: any press ends that hint
            // The skin's ⏭ button moves Cover Flow (card AE).
            if top.screen == .coverFlow { return moveCoverFlow(1, wheel: false) }
            skipKey(true)

        case .prev:
            if top.screen == .coverFlow { return moveCoverFlow(-1, wheel: false) }
            skipKey(false)

        case .transport(let key):
            // CLA-224: the lock card shows the song that plays, so its keys skip no screen
            // branch (a selected row, Search, Cover Flow): only Now Playing's own work.
            guard s.current != nil else { return }
            switch key {
            case .playPause: playPause()
            case .next: skipKey(true)
            case .prev: skipKey(false)
            }
        default: break
        }
    }
    @inline(never) mutating func applyPlayback() {
        switch action {
        case .tick:
            // CLA-338: an early Play waited its longest for the last run's song: Shuffle Songs.
            if s.resumePlayDue(at: now) {
                s.resumeBox.value.playOnRestore = false
                s.resumeBox.value.waiting = nil; s.resumeBox.value.reading = false
                shuffleSongs()
            }
            // CLA-247: Cover Flow waited its longest for the playlist list: it opens with the albums.
            if let end = s.coverFlowHoldEnd, now >= end { endCoverFlowHold(atLimit: true) }
            // Paid flow (Jason 23:50 JST 12-07): the free time ends; a locked Mac gets the pay
            // screen, which stays. A song that plays stops; it plays again after "It's yours.".
            if s.freeTimeDue(at: now) {
                settleFreeTime()
                // Codex on #621: the time ends while Settings > Sign in waits; the song stops too
                // and plays again after "It's yours.".
                if s.freeTimeUp && s.isPlaying && s.stack.contains(where: { $0.screen == .pay }) {
                    s.payResume = s.current
                    s.payTrack = s.current.flatMap { s.track($0) }
                    stop()
                }
            }
            if s.payLockDue { payWall(resume: s.isPlaying ? s.current : nil) }
            if s.toastUntil > 0 && now > s.toastUntil { s.toast = ""; s.toastUntil = 0 }
            if s.readOverdue(at: now) {  // CLA-170: a silent read
                s.readsPending = s.readsPending.filter { now - $0.value < readWait }
            }
            // Card BA, change 195: the tip after 3 pulses, then the end after 10 s.
            if s.hint != nil && s.hintDue > 0 && now >= s.hintDue { if s.hintTip { endHint(done: true) } else { s.hintTip = true } }
            if s.namesHold > 0 && now >= s.namesHold { endHeldRead() }  // change 191: every name has shown
            if s.beatUntil > 0 && now >= s.beatUntil {  // "You’re in" moves on
                s.beatUntil = 0
                if top.screen == .loggedIn { setupNext() }
                if top.screen == .spotifyApp && s.spotifyApp == true { leaveSpotifyApp() }
                if top.screen == .premium && s.premiumFound { setupNext() }
                if top.screen == .yourMusic && s.setupDone { s.stack = [Frame(screen: .main)] }
            }
            if top.screen == .activate { activateTick() }
            if top.screen == .pay {
                // Codex on #621: the Mac joined while the new-version notice covered the pay screen.
                if s.activated && s.payStep != .joined { s.payStep = .joined; s.payJoinedAt = now }
                payTick()
            }
            if s.artUntil > 0 && now > s.artUntil {  // the covers follow the row
                s.artUntil = 0
                if let row = s.halfRow { s.artRow = row }
            }
            if s.artLoopUntil > 0 && now > s.artLoopUntil {  // CLA-303: the next set, after a loop
                // CLA-226 (Codex on #873): not while the phone's screen is dark. The dark copy holds
                // the covers still at the dark time; a new set would make that held cover jump.
                if env.artMoves() && !s.backlightDark { s.renewArt() } else { s.artLoopUntil = s.nextArtLoop(after: now) }
            }
            // The volume bar hides, and a slider goes back to the progress bar.
            if s.overlayUntil > 0 && now > s.overlayUntil { s.overlayUntil = 0; s.nowMode = .volume }
            if s.scrollUntil > 0 && now > s.scrollUntil { s.scrollUntil = 0 }
            if s.letterUntil > 0 && now > s.letterUntil { s.letterUntil = 0 }
            checkBeta()

        case .position(let t, let gen):
            // Soon after a seek, a position far from the target is from an earlier seek.
            // With Repeat One, a seek near the end can wrap to the start of the same track.
            let since = now - s.seekAt
            let end = s.current.flatMap { s.track($0)?.duration } ?? .infinity
            let wrapped = s.repeatMode == .one && s.seekTarget >= end - seekSettle && t <= seekSlack + since
            if gen == s.seekGen && s.current?.track == s.seekTrack && since < seekSettle && !wrapped
                && abs(t - s.seekTarget) > seekSlack + since { return }
            guard let ref = s.current, gen == s.playGen else { return }
            let last = s.t
            s.t = t; s.beforeLoad = nil; s.loadPending = false  // the load plays
            // Paid flow: the last free song went back to its start (Repeat One, or a list of one).
            // Not when the person seeks back to the start; a wrap after a seek to the end is a loop.
            let seekBack = since < seekSettle && s.seekTarget < loopSlack
            // A song with no known length (its read failed): a jump back from past the count is a loop.
            let nearEnd = end.isFinite ? last >= end - loopSlack : last >= freeSongSeconds
            if s.payGated && nearEnd && t < loopSlack && !seekBack { return payWall(resume: ref) }
            // Paid flow: a song counts once, after `freeSongSeconds` (a seek counts as play).
            if s.freeCounts && t >= freeSongSeconds && s.freeSongs.count < freeSongLimit && !s.freeSongs.contains(ref.track) {
                s.freeSongs.append(ref.track)
            }

        case .volumeReported(let percent):  // Spotify's volume stays in `volume` / `spotifyVolume`
            guard s.service != .spotify else { return }
            let volume = clamp(percent, 0, 100)
            // The phone's side buttons show the volume bar on Now Playing, as the wheel does. The
            // echo of our own `.setVolume` and the first read at start bring no new value, so they
            // open nothing. An open scrub, shuffle or repeat slider stays, so a turn is not cut.
            if volume != s.volume && s.features.buttonVolumeBar && top.screen == .now
                && s.current != nil && s.nowMode == .volume {
                s.overlayUntil = now + 1.5
            }
            s.volume = volume

        case .trackEnded(let gen):  // the engine already stopped; Repeat One and All never end
            guard s.isPlaying, s.current != nil, gen == s.playGen else { return }
            if s.payGated { return payWall(resume: s.current) }  // paid flow: the last free song ended
            s.isPlaying = false; s.t = 0

        case .trackChanged(let id, let playing, let gen):
            // Same playlist. A track that is not in our copy of it still shows as current, by ID.
            guard s.current != nil, gen == s.playGen else { return }
            s.isPlaying = playing; s.beforeLoad = nil; s.loadPending = false; s.failedPick = nil  // the load plays
            if let ref = s.current, ref.track != id, s.payGated { return payWall(resume: TrackRef(playlist: ref.playlist, track: id)) }  // paid flow: another song came
            if s.current?.track != id {
                // CLA-170: an unknown song keeps the last known words (fast Next: still the first one's).
                if let known = s.current.flatMap({ s.track($0) }) { s.heldWords = NowWords(title: known.title, artist: known.artist) }
                s.current?.track = id; s.t = 0
            }
            readIfUnknown(id)

        case .audioBadge(let badge, let id):
            // The phone only. A late report for an earlier song does not change the mark.
            guard s.features.audioBadge else { return }
            // CLA-318: a report before its song is kept for it (`audioReportAhead`).
            if s.current?.track == id { s.audioReport = AudioBadgeReport(badge, track: id) } else { s.audioReportAhead = AudioBadgeReport(badge, track: id) }

        case .libraryAddEnded(let result, let id):
            let shown = s.addsRunning.removeValue(forKey: id) == true
            // #809: a late answer for an earlier song is dropped (CLA-320: also a failure after "Added").
            guard s.current?.track == id else { return }
            // CLA-320: "Added to Library" showed at the start; only a failure says more.
            guard shown else { return toast(result.toast) }
            if result == .failed || result == .offline { toast(LibraryAdd.failed.toast) }

        case .libraryAddStarted(let id):
            // CLA-320: Apple's add starts: "Added to Library" now, while that song still plays.
            guard s.addsRunning[id] != nil, s.current?.track == id else { return }
            s.addsRunning[id] = true
            toast(LibraryAdd.added.toast)

        case .trackRead(let id, let track):
            // Not asked for in this session, for example a read from before a sign-out.
            guard s.trackReads.contains(id) else { return }
            s.readsPending[id] = nil  // CLA-170: answered, so the words wait no more
            guard let track else { return }  // failed: the ID stays, so it is not read again
            s.trackReads.remove(id)
            keepExtra(track)

        case .resumeRead(let list, let id, let tracks):
            // CLA-331: only the read that the restore waits on (not one from before a sign-out).
            guard s.resumeBox.value.reading, let spot = s.resumeBox.value.waiting, spot.list == list, spot.track == id else { return }
            s.resumeBox.value.reading = false
            // CLA-338: an early Play: the song plays if it is found, else Shuffle Songs, as before.
            let play = s.resumeBox.value.playOnRestore
            s.resumeBox.value.playOnRestore = false
            guard let tracks else {
                s.resumeBox.value.failed = true  // tried again later
                if play { s.resumeBox.value.waiting = nil; shuffleSongs() }
                return
            }
            s.resumeBox.value.waiting = nil
            // The song is gone from its list: nothing shows, as at a first start.
            guard let song = tracks.first(where: { $0.id == id }), s.current == nil, spot.service == s.service else {
                if play && s.current == nil { shuffleSongs() }
                return
            }
            keepExtra(song)  // its words and cover, with no change to the lists
            s.current = TrackRef(playlist: list, track: id)
            s.t = song.duration > 0 && spot.t >= song.duration ? 0 : spot.t
            s.isPlaying = false; s.heldWords = nil
            s.resumeBox.value.pick = s.current  // paused: Play loads it (`playResumePick`)
            // CLA-348: its list reads quietly later (`resumeListRead`), so the count fills in.
            if !list.isEmpty, !s.loadedTracks.contains(list) { s.resumeBox.value.list = list }
            // Codex on #895: the new Now Playing row goes on top. A row the person picked stays
            // picked; an untouched menu stays on the top row (CTO Q3).
            for f in s.stack.indices where s.stack[f].screen == .main && s.stack[f].sel > 0 { s.stack[f].sel += 1 }
            if play, let pick = s.resumeBox.value.pick {  // CLA-338: Now Playing opens, as for Play on a list
                s.nowMode = .volume
                s.stack.append(Frame(screen: .now))
                playResumePick(pick)
            }

        case .adopted(let id, let pl, let playing, let t, let gen):
            // CLA-331 (Codex on #895): a restored song that was not loaded yet gives way to the
            // song Spotify really plays; its Now Playing row is already on top.
            let restored = s.current != nil && s.current == s.resumeBox.value.pick
            guard s.current == nil || restored, gen == s.playGen else { return }  // a load or a newer one came first
            if s.activateGated && s.stack.first?.screen == .activate { return }  // CLA-140: nothing plays behind Activate
            // Codex on #599: after the free songs, a launch takes over only a counted song, so
            // Play cannot resume another one that Spotify holds.
            if s.payGated && !s.freeSongs.contains(id) { return }
            s.current = TrackRef(playlist: pl ?? "", track: id)  // "" is no playlist of ours
            s.heldWords = nil  // CLA-170: no earlier song
            s.isPlaying = playing; s.t = t
            if restored { s.resumeBox.value.pick = nil } else { shiftMainSelection(by: 1) }  // the new Now Playing row goes on top: keep the pick
            readIfUnknown(id)

        case .playbackFailed(let msg, let gen):
            guard s.current != nil, gen == s.playGen else { return }
            s.isPlaying = false; s.beforeLoad = nil; s.loadPending = false  // the load, if any, has ended
            if top.screen != .spotifyApp { toast(msg) }  // card BB says it there

        case .loadFailed(let msg, let gen):
            guard s.current != nil, gen == s.playGen else { return }
            // CLA-331 (CTO on #895): the last run's song stays on screen, paused at its place, and
            // Play loads it again, on any service.
            if let started = s.resumeBox.value.started, started == s.current {
                s.resumeBox.value.started = nil
                s.resumeBox.value.pick = started
                s.isPlaying = false; s.beforeLoad = nil; s.loadPending = false; s.failedPick = nil
                if top.screen != .spotifyApp { toast(msg) }
                return
            }
            s.failedPick = s.service == .appleMusic && s.beforeLoad != nil ? s.current : nil
            // Show what really plays: the track from before the load, or nothing. If Spotify
            // does not play it as shown, the engine's next report corrects it.
            if let before = s.beforeLoad {
                s.current = before.current; s.t = before.t; s.isPlaying = before.isPlaying
                // CLA-331 (Codex on #895): the restored song comes back as it was, not loaded.
                if before.current == s.resumeBox.value.parked { s.resumeBox.value.pick = before.current; s.failedPick = nil }
            } else {
                s.current = nil; s.t = 0; s.isPlaying = false
                shiftMainSelection(by: -1)
                // No empty Now Playing: back to the list the load came from, with the toast there.
                if top.screen == .now && s.stack.count > 1 { s.stack.removeLast(); s.nowMode = .volume; s.overlayUntil = 0 }
            }
            s.beforeLoad = nil; s.loadPending = false
            if top.screen != .spotifyApp { toast(msg) }
        default: break
        }
    }
    @inline(never) mutating func applyLibrary() {
        // CLA-223: a real change of the library (a sync that adds or removes a playlist or a
        // song) makes the merged Songs list old. It stays read (its rows stay on screen) and
        // becomes stale, so the usual refresh reads it again (`Library.reread`, which reads Songs
        // and each playlist again): at once when it shows, else when Songs opens. A first read
        // of another list (`tracksLoaded`, `artTracksRead`: covers, Artists, opening a playlist)
        // brings no change, and a refresh only when its songs changed.
        // `-.infinity`: stale at any time, also soon after launch.
        switch action {
        case .playlistsLoaded where s.loadedTracks.contains(Playlist.allSongsID),
             .playlistsRefreshed where s.loadedTracks.contains(Playlist.allSongsID):
            s.readAt[Playlist.allSongsID] = -.infinity
        case .tracksRefreshed(let id, let tracks) where s.loadedTracks.contains(Playlist.allSongsID):
            if id != Playlist.allSongsID, let tracks, tracks != s.tracks(in: id) { s.readAt[Playlist.allSongsID] = -.infinity }
        default: break  // `.libraryStale` makes every list stale
        }
        if top.screen == .tracks(playlist: Playlist.allSongsID), s.signedIn, s.isLoaded(top.screen) {
            refreshIfStale(top.screen)  // the merged list on screen reads again now
        }
        switch action {
        case .readFailed(let token, let status):
            guard top.loading, top.token == token else { return }  // stale read
            top.failStatus = status.map { Int32(clamping: $0) }
        case .libraryCounted(let count):
            s.libraryCount = count  // `app_speed` takes it (BetaEvent.swift)
        case .artistsLoaded(let token, let artists):
            guard top.loading, top.token == token else { return }  // stale load
            if let artists {
                s.artists = artists.sorted { Playlist.nameOrder($0.name, $1.name) }
                s.artistsLoaded = true
                s.readAt[AppState.artistsKey] = now
            }
            finishLoad(token, ok: artists != nil)

        case .artistsRefreshed(let artists):
            guard s.refreshing.remove(AppState.artistsKey) != nil else { return }
            defer { readAgainIfOld(AppState.artistsKey) }
            guard let artists else { return }
            let old = s.rows(for: Frame(screen: .artists))
            s.artists = artists.sorted { Playlist.nameOrder($0.name, $1.name) }
            s.artistsLoaded = true  // CLA-183: Search's quiet read can be the first one
            s.readAt[AppState.artistsKey] = now
            keepSelection(on: .artists, old: old)

        case .playlistsLoaded(let token, let playlists):
            guard top.loading, top.token == token else { return }  // stale load
            if let playlists { setPlaylists(playlists); keepCoverFlow() }
            finishLoad(token, ok: playlists != nil)

        case .playlistsRefreshed(let playlists):
            // Not asked for in this session, for example from before a sign-out.
            guard s.refreshing.remove(AppState.readKey(.playlists)) != nil else { return }
            defer { readAgainIfOld(AppState.readKey(.playlists)) }
            // CLA-74: Liked Songs was read first, and "Getting your music" waits for the list.
            let waiting = s.namesHold == .infinity
            guard let playlists else {
                if waiting { endHeldRead() }  // no names to show: setup goes on
                endCoverFlowHold()  // CLA-247: a failed read: Cover Flow opens with the albums
                return
            }
            let old = s.rows(for: Frame(screen: .playlists))
            setPlaylists(playlists)
            keepSelection(on: .playlists, old: old)
            keepCoverFlow()
            endCoverFlowHold()  // CLA-247: the playlists are in
            if top.screen == .yourMusic && top.loading { s.namesAt = now }  // the names fill in from now
            if waiting && !holdForNames() { endHeldRead() }  // no playlists: setup goes on

        case .activated:
            // Card BM, change 258: back from System Settings, Access is off checks again. With
            // access, setup goes on as after Allow; still none, the screen stays as it is.
            if top.screen == .accessOff && !s.restoring {
                s.authAttempt += 1; s.restoring = true
                fx.append(.restoreSession(token: s.authAttempt))
                return
            }
            refreshShown()

        case .libraryStale:
            s.readAt = [:]
            s.staleReads = s.refreshing  // CLA-274: their answers can be from before the change
            refreshShown()

        case .coversRemembered(let covers):
            s.rememberedArt = Array(covers.filter(\.allowed).prefix(mainArtCount))
            if s.mainArt.isEmpty { s.mainArt = s.rememberedArt.map(\.track) }

        case .tracksRefreshed, .artTracksRead: applyRefresh()

        case .tracksLoaded(let token, let id, let tracks):
            // CLA-173: read behind the covers, while they still show.
            let onCovers = s.startOnCovers && s.startToken == token && top.screen == .coverFlow
            // CLA-257: the panel that a cover tap opened, read while Now Playing is still over it.
            let n = s.stack.count
            let underNow = s.panelSong != nil && n >= 2 && top.screen == .now && s.stack[n - 2].loading && s.stack[n - 2].token == token
            guard onCovers || underNow || (top.loading && top.token == token) else { return }  // stale load
            if let tracks {
                if let i = s.library.firstIndex(where: { $0.id == id }) {
                    s.library[i].tracks = tracks; s.library[i].trackCount = tracks.count
                } else if id == Playlist.likedSongsID {
                    s.library.insert(Playlist(id: id, name: s.likedSongsName, tracks: tracks), at: 0)
                } else {
                    s.library.append(Playlist(id: id, name: "", tracks: tracks))
                }
                s.loadedTracks.insert(id)
                s.readAt[id] = now
            }
            if underNow {
                s.stack[n - 2].loading = false
                s.stack[n - 2].error = s.offline || tracks == nil
                if let wait = s.panelSong, !s.stack[n - 2].error, let row = s.panelRow(of: wait.song, in: wait.album) {
                    s.stack[n - 2].sel = row
                    s.stack[n - 2].off = max(row - s.panelRowsShown + 1, 0)
                }
                s.panelSong = nil
                if s.coverTap != nil { s.coverTap?.stack = s.stack }  // a read is no change of the person's: the fly goes on
                return
            }
            // CLA-247: the albums are in, and Cover Flow still waits for the playlist list.
            if tracks != nil, !onCovers, s.coverFlowHoldAt != nil, top.screen == .coverFlow, top.token == token { return }
            if onCovers {
                s.startOnCovers = false; s.startToken = nil
                if tracks == nil || s.offline { return toast("Can’t reach \(s.words.service)") }
                return startList(id)  // an empty album plays nothing: the covers stay
            }
            if top.screen == .yourMusic, let tracks, !s.offline {
                // Card AY, change 191: "Getting your music" stays until every name has shown.
                // CLA-74: when the read at login ended before the playlist list came, it also
                // waits for the list. The bar and the counts end full, also if the last reports
                // come late; the count also sets the pace (changes 266 and 267).
                s.readDone = tracks.count; s.readTotal = tracks.count
                s.readAlbums = Set(tracks.compactMap { $0.album?.id }).count
                if s.firstReadSongs == nil { s.firstReadSongs = tracks.count; s.firstReadSongsAt = now }
                let listPending = s.namesAt == 0 && s.refreshing.contains(AppState.readKey(.playlists))
                if listPending { s.namesHold = .infinity }
                if listPending || (s.namesAt > 0 && holdForNames()) { return }
            }
            finishLoad(token, ok: tracks != nil)
            if top.screen == .yourMusic && !top.error { endFirstRead() }
        default: break
        }
    }
    /// A list read again and a list read for the covers, out of `applyLibrary`: one function
    /// for all of them came near the 512 KB of a macOS test thread (CLA-187, CLA-306).
    @inline(never) mutating func applyRefresh() {
        switch action {
        case .tracksRefreshed(let id, let tracks):
            guard s.refreshing.remove(id) != nil else { return }
            defer { readAgainIfOld(id) }
            guard let tracks, let i = s.library.firstIndex(where: { $0.id == id })  // the playlist is gone
            else { return }
            // The screens that show this list: the song list, and for Liked Songs, Albums and its albums.
            var screens = [Screen.tracks(playlist: id)]
            // The library's albums: each read album is its songs there, so it changes with them.
            // CLA-250: with the Library setting All, the All list holds the songs of the albums
            // that only playlist songs have, so they change with it.
            let withAll = id == Playlist.allSongsID && s.albumsHaveAll
            let albums = id == Playlist.libraryID || withAll ? s.library.map(\.id).filter(Album.isID) : []
            // CLA-250 step E: and the songs of the opened artists that only playlist songs have.
            let artists = withAll ? s.library.map(\.id).filter { Playlist.outsideArtistName($0) != nil } : []
            for f in s.stack where (s.readKey(f.screen) == id || albums.contains(s.readKey(f.screen)) || artists.contains(s.readKey(f.screen)))
                && !screens.contains(f.screen) {
                screens.append(f.screen)
            }
            let old = screens.map { s.rows(for: Frame(screen: $0)) }
            // CLA-250: the All list's albums show in Albums and Cover Flow too.
            let oldAlbums = id == Playlist.allSongsID && s.albumsHaveAll && !screens.contains(.albums)
                ? s.rows(for: Frame(screen: .albums)) : nil
            let oldArtists = withAll ? s.rows(for: Frame(screen: .artists)) : nil  // step E: and in Artists
            // The playing track left the list (or its album): keep its details for Now Playing.
            // An album that was not read shows its liked songs, so it changes with Liked Songs.
            let pl = s.current?.playlist ?? ""
            let shows = pl == id || albums.contains(pl) || artists.contains(pl)  // step E: an opened outside artist (Codex on #763)
                || (id == s.albumsList && Album.isID(pl) && !s.loadedTracks.contains(pl))
            let playing = shows ? s.current.flatMap { s.track($0) } : nil
            s.library[i].tracks = tracks; s.library[i].trackCount = tracks.count
            for j in s.library.indices where albums.contains(s.library[j].id) {
                // CLA-250 (Codex on #756): from the library or the All list, as `tracks(in:)` gives
                // them, so a library reread never empties an album that only playlists have.
                let album = s.library[j].id
                // CLA-250 step D: an album from outside the library that is still there keeps its
                // own read, the whole album from the catalog; one that left has no songs, and gets
                // its playlist songs again when it comes back (Codex on #757).
                if Album.songs(album, in: s.tracks(in: s.albumsList)).isEmpty && !s.library[j].tracks.isEmpty
                    && !s.albumSongs(album).isEmpty { continue }
                s.library[j].tracks = s.albumSongs(album); s.library[j].trackCount = s.library[j].tracks.count
                // Codex on #757: an outside album that left is read again at its next open, so
                // its screen gets the same songs as the queue (the kept catalog read).
                if s.library[j].tracks.isEmpty && Album.songs(album, in: s.tracks(in: s.albumsList)).isEmpty {
                    s.loadedTracks.remove(album); s.readAt[album] = nil
                }
            }
            // Step E: an opened artist from outside the library has the All list's songs, as the
            // player queues them; one that left has none and is read again at its next open.
            for j in s.library.indices where artists.contains(s.library[j].id) {
                let artist = s.library[j].id
                s.library[j].tracks = s.outsideArtistSongs(artist); s.library[j].trackCount = s.library[j].tracks.count
                if s.library[j].tracks.isEmpty { s.loadedTracks.remove(artist); s.readAt[artist] = nil }
            }
            if let ref = s.current, let playing, s.track(ref) == nil { keepExtra(playing) }
            s.readAt[id] = now
            for (screen, rows) in zip(screens, old) { keepSelection(on: screen, old: rows) }
            if let oldAlbums { keepAlbums(old: oldAlbums) }  // CLA-250
            if let oldArtists { keepSelection(on: .artists, old: oldArtists) }
            // Cover Flow opens again on the album it shows now, also when its album left.
            if let flow = s.stack.last(where: { $0.screen == .coverFlow }) {
                let albums = s.coverFlowAlbums
                if albums.indices.contains(flow.sel) { s.coverFlowAlbum = albums[flow.sel].id }
            }

        case .artTracksRead(let token, let id, let answer):
            guard s.artReads[id] == token else { return }  // a read from before a logout or reset
            s.artReads[id] = nil
            // CLA-335: Cover Flow waited for the All list: it shows its covers now (also on a failed read).
            defer { if id == Playlist.allSongsID { endCoverFlowHold() } }
            // CLA-348: the restored song's list. It goes in as any quiet read's list, with three
            // changes: an empty answer keeps nothing, the song on screen keeps its own copy, and
            // an album's list is kept hidden, as an opened album keeps it.
            let mine = s.resumeBox.value.listToken == token && s.resumeBox.value.list == id
            var kept = answer
            if mine {
                s.resumeBox.value.listToken = nil
                guard let read = answer else { s.resumeBox.value.listFailed = true; return }  // tried again later
                s.resumeBox.value.list = nil  // answered: not read again
                guard !read.isEmpty else { return }
                if let ref = s.current, ref.playlist == id, let shown = s.extraTracks.last(where: { $0.id == ref.track }),
                    let i = read.firstIndex(where: { $0.id == ref.track }) { kept?[i] = shown }
            }
            guard let tracks = kept, !s.loadedTracks.contains(id) else { return }
            let oldAlbums = id == Playlist.allSongsID && s.albumsHaveAll ? s.rows(for: Frame(screen: .albums)) : nil  // CLA-250
            let oldArtists = oldAlbums == nil ? nil : s.rows(for: Frame(screen: .artists))  // step E
            // Kept like an open's read, so opening the playlist later needs no read.
            if let i = s.library.firstIndex(where: { $0.id == id }) {
                s.library[i].tracks = tracks; s.library[i].trackCount = tracks.count
            } else if id == Playlist.likedSongsID {  // first, as an open's read puts it; not a Playlists row
                s.library.insert(Playlist(id: id, name: s.likedSongsName, tracks: tracks), at: 0)
            } else if id == Playlist.libraryID || id == Playlist.songsID || id == Playlist.allSongsID || Playlist.isArtistID(id) {
                // The main menu's covers on Apple Music, the read-ahead of Songs, or an artist's covers on
                // Artists (CLA-222), kept as an open's read keeps them; not a Playlists row.
                s.library.append(Playlist(id: id, name: "", tracks: tracks))
            } else if mine && Album.isID(id) {  // CLA-348: hidden, kept once by `setPlaylists`
                s.library.append(Playlist(id: id, name: "", tracks: tracks))
            } else {
                return  // the playlist is gone
            }
            s.loadedTracks.insert(id)
            s.readAt[id] = now
            if let oldAlbums { keepAlbums(old: oldAlbums) }
            if let oldArtists { keepSelection(on: .artists, old: oldArtists) }
        default: break
        }
    }
    @inline(never) mutating func applySession() {
        switch action {
        case .launch:
            if s.signOutPending { sendSignOut() }  // paid flow: the call failed before
            guard !s.signedIn, s.stack == [Frame(screen: .login)] else { return }
            if !s.setupDone { s.stack = [Frame(screen: .hello)]; s.helloAt = now }
            // CLA-120: after setup, the app opens on the main menu at once, with no slide, and
            // the stored login is checked behind it. Its failures show their screens as before.
            // With the Spotify app missing, the login screen stays: the restore goes on to it.
            // CLA-140: a set-up Mac that is not activated sees only Activate. The stored login is
            // restored after it (setupNext), so nothing reads or plays behind it.
            if s.setupDone && s.activateGated { s.stack = [Frame(screen: .activate)]; return }
            if s.setupDone && !(s.spotifyApp == false && s.service == .spotify) { s.stack = [Frame(screen: .main)] }
            restore(ask: false)

        case .readProgress(let id, let done, let total, let albums):
            guard top.screen == .yourMusic, top.loading, s.namesHold == 0, id == s.readKey(.yourMusic) else { return }
            // Each report hops to the main actor in its own task, so two can come out of order.
            // For the same read, the count never goes back.
            s.readDone = total == s.readTotal ? max(s.readDone, done) : done
            s.readTotal = total
            s.readAlbums = max(s.readAlbums, albums)
            if total > 0 && s.firstReadSongs == nil { s.firstReadSongs = total; s.firstReadSongsAt = now }  // changes 266 and 267

        case .spotifyAppFound(let found):
            let was = s.spotifyApp
            s.spotifyApp = found
            if top.screen == .spotifyApp {
                // Card BB, change 174: "Linked" shows for a beat, then Clasify goes on.
                if found && was != true { s.beatUntil = now + AppState.beatTime }
                if !found { s.beatUntil = 0 }
            } else if !found && s.signedIn && s.setupDone && s.service == .spotify {
                // Change 131: the app went away while Clasify was open (a play found it gone).
                // The screen opens over this one, and closes back to it when the app is found.
                if top.screen == .loggedIn {  // over "You’re in", it takes its place: then on to the main menu
                    s.beatUntil = 0
                    s.stack = [Frame(screen: .spotifyApp)]
                } else {
                    s.stack.append(Frame(screen: .spotifyApp))
                }
            }

        case .restored(let token, let ok):
            guard s.restoring, s.authAttempt == token else { return }  // from before a reset
            s.restoring = false
            // CLA-120: the main menu showed while the stored login was checked. With none, the
            // login screen shows, as before.
            let onMain = !s.signedIn && s.setupDone && s.stack.first?.screen == .main
            guard ok else {
                if onMain { s.stack = [Frame(screen: .login)] }
                return
            }
            s.signedIn = true; fx.append(.prefetch)
            if onMain && top.loading {  // a list opened meanwhile: its read starts now
                s.tok += 1
                if s.shuffleToken == top.token { s.shuffleToken = s.tok }
                if s.startToken == top.token { s.startToken = s.tok }
                top.token = s.tok
                fetch(top.screen)
            }
            // CLA-250 (Codex on #756): Albums or Cover Flow opened meanwhile: the All list's
            // albums read now too.
            if top.screen == .albums || top.screen == .coverFlow || top.screen == .artists { readAllForAlbums() }
            // During setup, Hello and the color pick stay. The login screen goes on, and so does
            // Access is off after access was turned on (card BM, 258).
            if top.screen == .login || top.screen == .accessOff { setupNext() }
            if top.screen == .premium {
                // "Check again" found Premium: the green check for a beat, then on (screen 135).
                s.premiumFound = true; s.premiumAt = now
                s.beatUntil = now + AppState.beatTime
            }

        case .notPremium(let token):
            // Only for the login or restore that runs now, or a session that is in. A late one
            // from an older attempt ("Open browser again"), a logout or a reset is dropped.
            let login = token != nil && (top.screen == .auth || top.screen == s.promptScreen) && top.token == token
            if let token {
                guard login || (s.restoring && s.authAttempt == token) else { return }
            } else {
                guard s.signedIn, !(s.activateGated && s.stack.first?.screen == .activate) else { return }  // CLA-140
            }
            s.restoring = false
            s.authAttempt += 1  // a late result of this login is stale
            s.activateHandOver = false
            if top.screen == .premium { return }  // "Check again": still no Premium, no change
            // A restore at launch during setup: Hello and the color pick stay. The browser
            // login after them shows the Premium screen.
            if !login && !s.signedIn && [.hello, .pickBody, .color].contains(top.screen) { return }  // CLA-202: not the phone's login on Color
            signOut()  // the session ended, and the library belongs to that account
            s.stack = [Frame(screen: .premium)]
            s.premiumFound = false; s.premiumAt = 0

        case .authDone(let token, let ok):
            // The Apple Music prompt answers on Pick Your Music (card BM, change 258).
            let prompt = top.screen == s.promptScreen
            guard top.screen == .auth || prompt, top.token == token else { return }  // stale attempt
            // A login that worked counts even if the app went offline since: its token is saved.
            // Card AX: a failed login says so in place of the wait (171). One that worked shows
            // "You’re in" for a beat (175), then goes on.
            if !ok && prompt { s.stack[s.stack.count - 1].token = 0; return }  // a press asks again
            if !ok { s.activateHandOver = false; s.stack[s.stack.count - 1] = Frame(screen: .loginFailed); return }
            s.signedIn = true; s.sessionEnded = false
            fx.append(.prefetch)
            guard s.features.youreInScreen else { return setupNext() }  // CLA-276: the phone goes on at once
            s.stack = [Frame(screen: .loggedIn)]
            s.beatUntil = now + AppState.beatTime

        case .offline(let on):
            if on && s.isPlaying { s.isPlaying = false; fx.append(.pause); toast("Paused while you’re offline") }
            s.offline = on

        case .batteryChanged(let battery):
            s.battery = battery

        case .betaBuild(let beta):
            // Card BV: once a launch, betas only, and not on an ended beta (313: its screen has Get New Beta).
            let first = s.beta == nil
            s.beta = beta
            // A launch build asks too (its own feed), and never ends (`timedBeta` is nil).
            if first, let beta = s.newBuildNotices, beta.launch != s.noticeLaunch {  // the other feed's numbers (Codex on #605)
                (s.newBeta, s.betaNoticed, s.noticeLaunch) = (nil, nil, beta.launch)
            }
            if first, let beta = s.newBuildNotices, beta.launch || now < beta.endsAt, s.features.betaNotices {  // CLA-202: not on the phone
                fx.append(.checkLatestBeta)
                s.newBetaNow = s.newBeta  // a build found before shows at once, with no wait
            }
            checkBeta()

        case .libraryWords(let words):
            s.words = words
            s.addsRunning = [:]  // CLA-320: a service switch drops the answers of adds that ran (`serviceGen`)

        case .catalogPlays(let plays, let token):
            // The login or restore that runs now only, as for `.notPremium` (Codex on #770).
            let login = (top.screen == .auth || top.screen == s.promptScreen) && top.token == token
            guard login || (s.restoring && s.authAttempt == token) else { return }
            s.catalogPlays = plays

        case .accessDenied(let token):
            // Change 258: from the prompt on Pick Your Music, or from a restore.
            let prompt = top.screen == s.promptScreen && top.token == token
            guard prompt || (s.restoring && s.authAttempt == token) else { return }
            s.restoring = false
            s.authAttempt += 1  // a late result of this login is stale
            if !prompt && !s.signedIn && [.hello, .pickBody, .color].contains(top.screen) { return }  // setup goes on to the pick
            signOut()
            s.stack = [Frame(screen: .accessOff)]

        case .expire:
            // Forget the stored login too, so that a later .launch does not restore it. The login
            // screen says "Log in again", and after the login the main menu opens (change 181).
            if s.signedIn { signOut(); s.sessionEnded = true; fx.append(.logOut) }

        case .accountChanged:
            guard s.features.accountWatch, s.signedIn, s.setupDone, s.service == .appleMusic, !s.restoring else { return }
            signOut(); fx.append(.logOut)  // the player stops; the library forgets its reads
            // Codex on #779: the same service again, so the Store's `serviceGen` drops the old
            // account's reads that still run (on the phone nothing else listens to it).
            fx.append(.setService(s.service))
            // CLA-120: the main menu shows while the login is checked, and `.restored` reads
            // the new account's library (`.prefetch`). No access or no login: their screens.
            s.stack = [Frame(screen: .main)]
            s.authAttempt += 1; s.restoring = true
            fx.append(.restoreSession(token: s.authAttempt, ask: false))

        case .menuBarClick(let shown):
            // 348: the first setup always shows in the window, so the icon does not hide it.
            fx.append(shown && s.setupDone ? .hideWindow : .showWindow)
        case .closeWindow:
            if s.setupDone { fx.append(.hideWindow) }
        case .deviceTurned(let turned):
            s.deviceTurned = turned

        case .controlLost(let reason):
            guard s.controlLostAt == nil else { return }  // one loss until control comes back
            // CLA-203: our own quit stops or pauses Spotify, and the player then sees no device.
            // That is no loss. A loss that came before the quit was sent already.
            guard !s.quitting else { return }
            s.controlLostAt = now
            fx.append(.track(.controlLost(reason, service: s.service)))

        case .willQuit:
            s.quitting = true  // CLA-203
            settleFreeTime()  // the use up to the quit
            // CLA-189 (Jason 16:04 JST 11-25): a quit stops our Spotify music, as a real iPod
            // turns off. Spotify only (Jason 16:08 JST): Apple Music and On This Mac get nothing.
            if s.service == .spotify { fx.append(.quitPlayer) }
        case .window(let spot):  // also for `day_active` (dayEvents)
            settleFreeTime()
            s.freeWindowShown = spot != nil
            s.freeShownAt = s.freeTimeCounts ? now : nil
        case .used, .view3D, .outsideMusic, .daySend, .inputUsed: break  // only for `day_active` (dayEvents)
        case .note: break  // only for the timeline (`Store.timeline`)
        case .analyticsOn(let on): s.analyticsOn = on
        case .hintsTrial(let on): s.hintsTrial = on
        case .appProblems(let problems):
            // The budget is for the whole run: MetricKit can hand over reports more than once.
            for problem in problems.prefix(max(0, AppProblem.maxPerLaunch - s.problemsSent)) {
                s.problemsSent += 1
                fx.append(.track(.appProblem(problem, service: s.service)))
            }
        case .appStarted(let ms): s.startMs = ms

        case .controlBack:
            guard let lost = s.controlLostAt else { return }
            s.controlLostAt = nil
            fx.append(.track(.controlBack(seconds: max(0, Int((now - lost).rounded())), service: s.service)))

        case .arrived:
            guard !s.arrived else { return }
            s.arrived = true
            if top.screen == .hello { s.helloAt = now }  // Hello starts as the device lands

        case .reset:
            stop()
            let (tok, gen, auth, art) = (s.tok, s.playGen, s.authAttempt, s.artTok)  // keep counters so callbacks from before the reset stay stale
            let nav = (s.navSeq, s.wholeSeq)  // keep the screen's identity, so the skin does not slide the reset screen in
            let settings = s.settings  // saved settings stay
            let (battery, spotifyApp, beta) = (s.battery, s.spotifyApp, s.beta)  // the Mac and the build, which a reset does not change
            let words = s.words  // the active service's library, which a reset does not change
            let use = s.launchUse  // CLA-203: this launch's counts go on (Codex on #531)
            let writer = s.hasLibraryWriter  // #809: the app's library writer stays
            s = AppState(platform: s.platform)  // CLA-202: the device stays
            s.launchUse = use; s.hasLibraryWriter = writer
            s.tok = tok; s.playGen = gen; s.authAttempt = auth; s.artTok = art; (s.navSeq, s.wholeSeq) = nav; s.settings = settings
            s.battery = battery; s.spotifyApp = spotifyApp; s.beta = beta; s.words = words
        default: break
        }
    }
    /// The paid flow and the build notices, out of `applySession`: one function for all of them
    /// came near the 512 KB of a macOS test thread (CLA-187, CLA-306).
    @inline(never) mutating func applyAccount() {
        switch action {
        case .activation(let activation, let request, let failure):
            if let request, request == s.activateAsked { s.activateAsked = 0 }  // CLA-146: the next check may go
            guard request == nil || request == s.activateRequest else { return }  // an older request
            // Card BW: a timer check with no connection waits for the next one; a press shows 327.
            if activation == .offline && request != s.activatePressed { return }
            // Paid flow: a Mac that signed out is not joined until the server knows it.
            if s.signOutPending && activation.isActive { return }
            // CLA-140: the app remembers "activated". A launch answer that says this remembered
            // Mac is not active locks it: Activate shows over everything.
            let lock = request == nil && s.activated && s.setupDone && s.stack.first?.screen != .activate
            switch activation {
            case .active: s.activated = true
            case .locked, .waiting, .off: s.activated = false
            case .full, .mailBusy, .offline: break
            }
            let step = s.activateStep
            s.activation = activation
            s.activateFailure = activation == .offline ? failure : nil
            switch activation {
            case .waiting(_, let mail): if let open = s.activateOpenMail, mail > open { s.activateOpenMail = nil }  // a new mail: 321
            case .locked: break  // no mail yet: 320 stays
            case .active, .full, .off, .mailBusy, .offline: s.activateOpenMail = nil; s.activateStopAt = 0
            }
            if activation.isActive && top.screen == .activate {  // 323, then Your Music
                s.activatedAt = now
                if !fx.contains(.showWindow) { fx.append(.showWindow) }  // CLA-153: myPod comes back from the browser
            }
            showActivateStep(since: step)
            // Paid flow: a launch build has no Activate step. A locked paid Mac (a refund) has no
            // free songs left, so the pay screen comes at every song start.
            if lock && !s.activated {
                if s.launchBuild { lockToPay() } else { lockToActivate(activation) }
            }
            // Paid flow: the link joined this Mac. "It's yours." over the screen that shows; then
            // that screen again. During setup it joins with nothing new on the screen.
            if request != nil && request == s.payKeyAsked {
                if s.activated && s.setupDone && top.screen != .pay {
                    s.stack.append(Frame(screen: .pay))
                    s.payResume = nil; s.paySignIn = false; s.payOpenedAt = now; s.payTrack = nil
                }
            }
            if top.screen == .pay && s.activated && s.payStep != .joined {  // "It's yours."
                s.payStep = .joined; s.payJoinedAt = now
                if !fx.contains(.showWindow) { fx.append(.showWindow) }  // myPod comes back from the browser
            }

        case .signedOutOfMyPod(let ok):
            s.signOutInFlight = false
            if ok {  // the server is the truth again; a status asked before this answer may be stale
                s.signOutPending = false
                dropStatusAnswers()
            }
            // An Open myPod link that waited for it: the person asks to join this Mac, so the
            // key goes now, also after a failed call (the mark goes, as in `.openKey`).
            if let key = s.payKeyHeld {
                s.payKeyHeld = nil
                claimKey(key)
            }
            // A Join that waited for it: the join page opens now, or the error line shows.
            guard s.payJoinHeld != 0 else { return }
            let flow = s.payJoinHeld
            s.payJoinHeld = 0
            guard flow == s.payFlow, top.screen == .pay, s.payStep == .waiting else { return }
            if ok { fx.append(.openJoinPage(flow: flow, signIn: s.paySignIn)) } else { s.payStep = .failed }

        case .openKey(let key):
            // Only a launch build that is not joined. The person asks to join this Mac, so a
            // sign-out mark goes: the server answers for this Mac again.
            guard s.launchBuild, !s.activated else { return }
            // Codex on #609: a sign-out the server did not hear yet goes first, so it cannot
            // undo this join when it lands late. The key waits for its answer, in memory only.
            if s.signOutPending {
                s.payKeyHeld = key
                sendSignOut()
            } else {
                claimKey(key)
            }

        case .joinFailed(let flow):
            guard flow == s.payFlow, top.screen == .pay, s.payStep == .waiting else { return }
            s.payStep = .failed

        case .storeOwned(let owned):
            guard s.features.storePurchase else { return }
            if owned {
                storeUnlocked()
            } else if s.activated {
                // A refund (Apple revoked the purchase): locked, as a refunded joined Mac.
                s.activated = false
                if s.setupDone { lockToPay() }
            }

        case .purchaseEnded(let flow, let result):
            guard s.features.storePurchase else { return }
            // Owned counts also after a Cancel or MENU: the person paid.
            if result == .owned { return storeUnlocked() }
            guard flow == s.payFlow, top.screen == .pay, s.payStep == .waiting else { return }
            switch result {
            case .owned: break
            case .canceled: s.payStep = .join; s.payOpenedAt = now  // back to "Join myPod"
            case .pending: break  // Ask to Buy: the answer comes later as `.storeOwned`; Cancel goes back
            // Designer 2 (mock E4, E5): a failure shows its line with "Join myPod" selected.
            case .failed, .notFound: s.payStep = .failed; s.payNotFound = result == .notFound; top.sel = 0
            }

        case .loginCarriesActivate(let token):
            guard top.screen == .auth, top.token == token, s.activateGated else { return }  // a stale login
            s.activateHandOver = true

        case .checkActivation:
            // Paid flow: myPod came to the front. The person may have paid or signed in.
            if s.launchBuild && s.setupDone {
                if top.screen == .pay && s.payStep == .waiting { return askActivation(Effect.checkActivation, pressed: false) }
                return payAsk()
            }
            // CLA-146: also on 322, after the 3 minutes. It does not start the 3 minutes again.
            guard top.screen == .activate,
                  [.browserOpen, .checkMail, .stopped].contains(s.activateStep) else { return }
            askActivation(Effect.checkActivation, pressed: false)

        case .latestBeta(let build):
            // Every answer is saved ("never miss"); only one before the first key may show now.
            s.newBeta = max(build, s.newBeta ?? 0)
            // The number on a notice that shows never changes under the user.
            if !s.touched && !s.betaNoticedNow && build > (s.newBetaNow ?? 0) { s.newBetaNow = build }
            checkBeta()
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
@inline(never) private func leaveNowLoading(_ s: inout AppState, _ token: Int, ok: Bool, offline: String, missing: String) -> String? {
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
private func searchKey(_ s: inout AppState, _ action: Action) {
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
