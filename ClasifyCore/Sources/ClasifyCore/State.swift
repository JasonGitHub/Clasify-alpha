import Foundation

public struct AppState: Equatable, Sendable {
    public var stack = [Frame(screen: .login)]
    public var tok = 0
    /// Bumped on every track load; engine callbacks echo it back.
    public var playGen = 0
    /// The last seek: its target, when it was sent, and its generation. The engine can still
    /// report a position from an earlier seek with the new generation. During a fast scrub,
    /// that old position made the diamond jump back, so `.position` ignores it for a short time.
    public var seekTarget: Double = 0
    public var seekAt: Double = 0
    public var seekGen = -1
    /// The track of the last seek. A seek near the end can move to the next track in the same
    /// generation, and the filter must not hold back that track's positions.
    public var seekTrack: String?
    /// Bumped on every login attempt; `.authDone` echoes it back.
    public var authAttempt = 0
    /// Token of a shuffle list load (`shuffleList`) that starts Shuffle Songs when it finishes.
    public var shuffleToken: Int?
    /// True when Shuffle Songs opened the shuffle list's loading frame itself (from the row or
    /// Play): Now Playing then takes that frame's place, so MENU goes back to where the person
    /// pressed (Jason 12-09). False when the person opened the list and pressed Play while it loads.
    public var shuffleTakesFrame = false
    /// CLA-173: Play on a playlist or album that was not read yet opens its list with its
    /// loading look. When the read with this token ends on top, Now Playing takes that frame's
    /// place and `startList` starts. Only one start waits: Shuffle Songs and a list start each
    /// clear the other, so the newer one wins.
    public var startToken: Int?
    public var startList = ""
    /// The start waits on Cover Flow's covers, with no frame: the album reads behind them. Any
    /// other input cancels it. A failed read shows a toast and stays on the covers.
    public var startOnCovers = false
    /// CLA-247: when Cover Flow, which shows the playlists, opened while the playlist list had
    /// never been read and its read was running: the open holds in its loading look until the
    /// list answers, or until `coverFlowHoldLimit` after this time. nil when no open holds.
    public var coverFlowHoldAt: Double?
    /// CLA-247: the longest that a Cover Flow open waits for the playlist list, in seconds.
    public static let coverFlowHoldLimit = 1.5
    /// CLA-335 (Jason "Ok" 12-15, A): the open also waits for the All list (CLA-250), which was
    /// never read and whose read runs; then it waits at most `coverFlowAllHoldLimit`.
    public var coverFlowHoldForAll = false
    /// CLA-335 (CTO on #898): the All read (its `artReads` token) that already held an open. One
    /// wait per read: a slow read holds the first open only; a later open shows at once.
    public var coverFlowAllHoldRead: Int?
    /// CLA-335: the longest that a Cover Flow open waits for the All list, in seconds.
    public static let coverFlowAllHoldLimit = 3.0
    public var signedIn = false
    /// The first launch setup ended once. Saved with the settings, so later launches skip
    /// Hello, the color pick and the first library read.
    public var setupDone = false
    /// The Spotify app is on this Mac, as the app last found it. Nil before the first check:
    /// setup then counts it as there, so that a slow check does not stop it.
    public var spotifyApp: Bool?
    /// Pick Your Music lists Apple Music first, because the Spotify app was not found (or not
    /// checked yet) when the screen opened (CLA-103). Set only when the screen opens, so the order stays the same
    /// while it shows and after MENU back to it. Not saved.
    public var appleMusicFirst = false
    /// This build is a beta (card BI v2), as the app read it from its signature. Nil for an
    /// ad-hoc build: it shows no BETA tag and never ends.
    public var beta: BetaBuild?
    /// The signing time of the beta whose warning showed (change 233: once). Saved with the
    /// settings, so a new beta warns again.
    public var betaWarned: Double?
    /// Card BV (change 312): the newest beta build that any check found, also a late one.
    /// Saved with the settings, so a later launch shows its notice at once ("never miss").
    public var newBeta: Int?
    /// Card BV (change 312): the newest beta build whose notice showed. Saved with the
    /// settings, so the notice shows once for each build.
    public var betaNoticed: Int?
    /// `newBeta` and `betaNoticed` came from the launch feed. A build of the other kind starts
    /// them again, so a beta's numbers never show or hide a launch build's notice (Codex on #605).
    public var noticeLaunch = false
    /// Card BV: the build whose notice may show on this launch: the saved one at launch, or the
    /// check's answer when it came before the first key or wheel turn. Not saved.
    public var newBetaNow: Int?
    /// The user pressed a key or turned the wheel on this launch. A later answer of the beta
    /// check then shows nothing; it is only saved (change 312). Not saved.
    public var touched = false
    /// The day-27 warning (233) showed on this launch, so the notice does not (313). Not saved.
    public var betaWarnedNow = false
    /// The notice showed on this launch: a newer answer shows nothing more. Not saved.
    public var betaNoticedNow = false
    /// CLA-140: this Mac activated, as the app remembers it (UserDefaults key `activate.done`).
    /// Set by the answer `.active`, cleared by `.locked`, `.waiting` and `.off`. While this is
    /// false, the launch shows Activate before anything else (CLA-156: the gate is always on).
    /// Log Out keeps it.
    public var activated = false
    /// Paid flow: the songs that counted on this Mac in a launch build, by ID, at most
    /// `freeSongLimit` (UserDefaults key `free.songs`). A song counts after `freeSongSeconds` of
    /// play. Kept when the Mac activates later; a beta build never adds to it.
    public var freeSongs: [String] = []
    /// Paid flow (Jason 23:50 JST 12-07): seconds of use while not joined, at most
    /// `freeTimeLimit` (UserDefaults key `free.seconds`). Only while the window shows, from the
    /// end of setup. Added at each window report (about once a minute) and when the limit passes.
    public var freeSeconds = 0.0
    /// Paid flow: the device window shows (the last `.window` report had a spot). Not saved.
    public var freeWindowShown = false
    /// Paid flow: the start of the use not yet in `freeSeconds`; nil while the time does not count.
    public var freeShownAt: Double?
    /// Paid flow: the pay screen's state, the song that plays after "It's yours.", and the
    /// times of the screen's open (the center hint), the wait, the next check and the unlock.
    /// None is saved.
    public var payStep = PayStep.join
    /// The Mac App Store version: the last `.failed` came from a restore that found no purchase.
    public var payNotFound = false
    public var payResume: TrackRef?
    /// Pay screen 2b: the song the screen shows as "UP NEXT" (a copy at lock time), nil for the
    /// box. Not saved.
    public var payTrack: Track?
    public var payOpenedAt = 0.0, payWaitAt = 0.0, payCheckAt = 0.0, payJoinedAt = 0.0
    /// Paid flow: one Join press, so a page URL from a press before a Cancel opens nothing.
    public var payFlow = 0
    /// Paid flow: the pay screen came from "Sign in" in Settings: Cancel goes back there.
    public var paySignIn = false
    /// Paid flow: this Mac signed out of myPod, and the server does not know it yet
    /// (`/v1/signout` had no answer). Saved (`pay.signedOut`). While it is set, the Mac is not
    /// joined, whatever the server says; the call goes again at the next start and before Join.
    public var signOutPending = false
    /// Paid flow: the status request of the last `mypod://open` key; 0 before any link.
    public var payKeyAsked = 0
    /// Paid flow: a `/v1/signout` call has no answer yet. Not saved.
    public var signOutInFlight = false
    /// Paid flow: an Open myPod key that waits for the sign-out's answer. Memory only; never
    /// saved or logged.
    public var payKeyHeld: String?
    /// Paid flow: the Join (its `payFlow`) that waits for the sign-out's answer before its page opens.
    public var payJoinHeld = 0
    /// CLA-97: the first launch with setup, in `Dependencies.now` time, and the first song
    /// event went out once. Saved with the settings. A Mac set up before CLA-97 has no time.
    public var firstLaunchAt: Double?
    public var firstSongSent = false
    /// CLA-181: `hint_step` `start` went out. Saved with the settings.
    public var hintStartSent = false
    /// CLA-97: the sender takes events (`Action.analyticsOn`). Not saved. While it is off,
    /// `first_song` is not made, so the next real play makes it again (CTO 22:40 JST).
    public var analyticsOn = false
    /// CLA-163, card CE.1: the hints trial (`hints.trial`) is on, so the tour has the menu bar
    /// step (`Action.hintsTrial`). Not saved: the app sends it at start. The switch is on when
    /// it is not set, so this is on for everyone unless the switch is set off.
    public var hintsTrial = false
    /// CLA-97 (A4): `app_problem` events made in this run, at most `AppProblem.maxPerLaunch`. Not saved.
    public var problemsSent = 0
    /// CLA-97: the newest beta build that started, for `app_updated`. Saved with the settings.
    public var lastBuild: Int?
    /// CLA-97, `app_speed`: when `.launch` came, the app's start time in ms, and the event went
    /// out on this launch. Not saved.
    public var startMs: Int?, speedSent = false
    /// CLA-186: `first_step` (`FirstSteps`), on the heap. It holds `launchedAt` too, so AppState
    /// does not grow (the reducer stack limit).
    var firstStepsBox = Heap(FirstSteps())
    /// CLA-97: features used after midnight while the day before waits for the next position
    /// report. They go to the new day when it starts. Not saved: a quit ends the waiting day.
    public var pendingFeatures: Set<Feature> = []
    /// CLA-97: when each open 3D view opened, and view seconds that wait like `pendingFeatures`.
    /// Not saved: a quit closes the views.
    public var viewOpen: [View3D: Double] = [:], pendingViews = [0.0, 0, 0]
    /// The time up to which each open view is counted: a view open over midnight counts its part
    /// of the day before at the day change.
    public var viewCounted: [View3D: Double] = [:]
    /// CLA-162: the last window report and its time. Not saved: a quit ends it.
    public var windowSpot: WindowSpot?, windowAt: Double?
    /// CLA-97: today's use, for `day_active`. Saved with the settings.
    public var today: DayUse?
    /// CLA-97: the copy of `today` that the settings save: about once a minute (Jason 23:07 JST).
    public var savedToday: DayUse?
    /// CLA-205: when the next part of the day goes out (`.daySend`); 0 until the first. Not saved.
    public var daySendAt = 0.0
    /// CLA-205: the day (yyyymmdd) of the last `day_active` that went out in this launch; 0 for none. Not saved.
    public var dayPartSent = 0
    /// CLA-97: the last position report while playing, and the track counted last. Not saved.
    public var dayPlayAt: Double?, dayTrack: String?, dayPosition: Double?
    /// CLA-97: when the player lost control, until it comes back. Not saved.
    public var controlLostAt: Double?
    /// CLA-203: since when the Spotify app on this Mac plays while myPod is not in control, as
    /// counted so far. nil when it does not. Not saved.
    public var outsideAt: Double?
    /// CLA-203: myPod quits (`.willQuit`). A quit cannot be cancelled, so it stays true. Not saved.
    public var quitting = false
    /// CLA-203: this launch's play use, for `app_closed`. On the heap, so `AppState` grows by one
    /// pointer only (reducer stack limit). Not saved.
    var launchBox = Heap(LaunchUse())
    /// CLA-97: the last setup step event, so the same step does not go out twice in a row. Not saved.
    public var lastSetupStep: SetupStep?
    /// CLA-143: the running login carries the activate page; Activate opens on 320. Not saved.
    public var activateHandOver = false
    /// CLA-128: this Mac's activation. The app sends the stored one before `.launch`. Not saved here.
    public var activation = Activation.locked
    /// CLA-180: why the activation server gave no answer, while `activation` is `.offline`. Not saved.
    public var activateFailure: ConnectionFailure?
    /// The newest request to the activation server; an older answer is dropped.
    public var activateRequest = 0
    /// Card BW: the newest request that a press sent. Only its "no connection" shows (327);
    /// a timer check that failed waits for the next one.
    public var activatePressed = 0
    /// Card BW: counts page opens and cancels, so a page URL that comes after Cancel or MENU is dropped.
    public var activateFlow = 0
    /// Card BW, 320: the browser page is open, and the server had sent this many mails then. nil: not on 320.
    public var activateOpenMail: Int?
    /// Card BW: the next timer check, and the end of the checks (3 minutes after the last
    /// open, send or "Check again", CLA-146). 0: no checks.
    public var activateCheckAt = 0.0, activateStopAt = 0.0
    /// CLA-146: the request on its way to the server, and when it went. 0: none.
    public var activateAsked = 0, activateAskedAt = 0.0
    /// Card BW, 323: when "Welcome to the beta" showed. Your Music follows after `activateBeat`.
    public var activatedAt = 0.0

    /// The device arrived at the first launch ever (card BR, change 288): until then the skin
    /// shows it turning in, and the reducer takes no input. Saved with the settings.
    public var arrived = true
    /// CLA-130: Cmd + a swipe holds the 3D device off its front (`Action.deviceTurned`). Not saved.
    public var deviceTurned = false
    /// When Hello (card AT) opened, in `Dependencies.now` time. A skin times the hello word,
    /// the center glow and the begin text from it.
    public var helloAt: Double = 0
    /// When the color pick (card AW) opened, and when the wheel first turned on it (0 before
    /// that). A skin times the fingertip dot, the hint and the center glow from them.
    public var colorAt: Double = 0, colorTurnAt: Double = 0
    /// When "You’re in" (card AX, change 175) or "Linked" on the Spotify App screen (card BB,
    /// change 174) moves on by itself. 0 when neither shows.
    public var beatUntil: Double = 0
    /// "Premium" shows on the Premium screen (card AX, screen 135): "Check again" found it,
    /// and Clasify goes on after `beatTime`.
    public var premiumFound = false
    /// When "Check again" was pressed, or Premium was found: the sync cable's light flows once
    /// from then. 0 before that.
    public var premiumAt: Double = 0
    /// Seconds that "You’re in", "Linked" and "Premium" show before the next step.
    public static let beatTime = 1.5
    /// The song count of the first read: its first total, or the songs it read. nil until the
    /// library gives one. It stays as it was first given, so the pace never slows down.
    public var firstReadSongs: Int?
    /// When the playlist names came during the first library read (card AY). A skin fills
    /// them in one by one from then. 0 before they come.
    public var namesAt: Double = 0
    /// How far the first library read is: `readDone` of `readTotal` songs, on `readAlbums`
    /// albums (card AY, change 188). 0 of 0 before the library knows the total.
    public var readDone = 0, readTotal = 0, readAlbums = 0
    /// The first library read ended before all its playlist names showed (card AY, change
    /// 191): "Getting your music" stays until then. 0 when it does not wait. Like every
    /// deadline that `.tick` ends, the app's ticker must check it, or `.tick` never comes.
    /// `.infinity` while the read has ended and the playlist list has not come yet (CLA-74):
    /// `.playlistsRefreshed` then sets the deadline, or ends the read.
    public var namesHold: Double = 0
    /// The names on the small screen during the first read: each fades in and rises over
    /// `nameFade`, `nameGap` after the one before it, from `nameStart` after they came. Six
    /// names have shown 2.5 s after they came (CLA-80). The 191 hold and the skin use these too.
    public static let nameStart = 0.5, nameGap = 0.34, nameFade = 0.3
    /// Seconds that the rest takes when the count comes after the names (Apple Music gives it
    /// only at the end of the read).
    public static let lateFinish = 0.2
    /// When `firstReadSongs` came. 0 before.
    public var firstReadSongsAt: Double = 0
    /// The Spotify session expired (card AX, change 181). The login screen then says "Log in
    /// again". A logout, a login that works and a reset clear it.
    public var sessionEnded = false
    /// A restore of the stored login runs. The login screen offers no Log in row meanwhile,
    /// so a browser login cannot race it. Skins show "Signing in…".
    public var restoring = false
    /// Liked Songs (once read) first, then the playlists. Each part loads when its screen opens.
    public var library: [Playlist] = [] { didSet { albumLists = AlbumListCache() } }
    /// The words of the active service's library ("Liked Songs" on Spotify), from the `Library`.
    public var words = LibraryWords.spotify { didSet { albumLists = AlbumListCache() } }
    /// CLA-250: `albums`, `coverFlowAlbums` and `outsideTracks`, kept until an input changes.
    var albumLists = AlbumListCache()
    /// The service that the Settings "Service" row shows after a press, until Settings closes.
    /// Leaving Settings switches to it (card BM, change 256). nil: no press since Settings opened.
    public var pendingService: MusicService?
    /// The covers that take turns on the main menu's right side. `refreshArt` sets them.
    public var mainArt: [Track] = []
    /// CLA-202: the main menu covers from the last session (`.coversRemembered`), which
    /// `refreshArt` shows until it has covers of its own. Empty after that, and after a log out.
    public var rememberedArt: [RememberedCover] = []
    /// The main menu row whose covers show. It follows the selection `artDelay` after the last
    /// change, so a fast scroll does not flicker.
    public var artRow: Row?
    /// When `artRow` takes the selected row. 0 when it already has it.
    public var artUntil: Double = 0
    /// Sets the random order of the covers. The reducer picks a new one with `env.random`
    /// each time the main menu opens.
    public var artSeed = 0
    /// CLA-303: the covers of the set before, which the set that shows leaves out while the pool
    /// has others, and the cover that may not come first (the last one of the set before, so no
    /// cover fades to itself). Empty and nil for the first set after the menu opens.
    public var artSkip: Set<String> = []
    public var artAvoid: String?
    /// CLA-315: the `artSeed` the set that shows was picked with from `artPool` (a default row).
    /// Nil when it came from another row, the playing song or the remembered covers, and when
    /// the menu opens. While it is the seed, a full set stays as the pool grows (`refreshArt`).
    public var artPicked: Int?
    /// CLA-303: when `MainArt` started the set that shows (the menu opened or the set changed).
    public var artSetAt: Double = 0
    /// CLA-303: when the set that shows gives way to `nextArt`: a moment before its first cover
    /// would come back (`artLead`). 0 when it does not change (not the main menu, a row with its
    /// own covers, not Apple Music, or `mainArtCount` covers or fewer in the pool).
    public var artLoopUntil: Double = 0
    /// CLA-303: the next set and its seed, picked when a set starts, so its covers load early.
    public var nextArt: [Track] = []
    public var nextArtSeed = 0
    /// The iPhone: the covers that the main menu opens with when the person comes back to it, picked
    /// when it closes (`pickMenuArt`). The first one stays loaded (`coversInUse`). Empty on the menu.
    public var menuArt: [Track] = []
    /// CLA-315 (Codex on #869): the size of `artPool` that `nextArt` was picked from, or -1 when
    /// the pool may have changed while a set stays (`refreshArt`). Then `armArtLoop` picks the
    /// next set again, with the same seed, from the whole pool.
    public var nextArtPool = 0
    /// The playlist list was read in this session.
    public var playlistsLoaded = false
    /// The library's artists in `Playlist.nameOrder`, with no tracks (card BN), and whether
    /// they were read in this session.
    public var artists: [Playlist] = [] { didSet { albumLists = AlbumListCache() } }
    public var artistsLoaded = false { didSet { albumLists = AlbumListCache() } }
    /// The `readAt` and `refreshing` key of the artists. No list ID starts with ":".
    public static let artistsKey = ":artists"
    /// The playlists (and `Playlist.likedSongsID`) whose tracks were read in this session.
    public var loadedTracks: Set<String> = []
    /// CLA-272 (Codex on #784): another song, or none, drops the quality report, so a return to
    /// an earlier song does not show its old report before a new one comes.
    public var current: TrackRef? {
        didSet {
            guard current?.track != oldValue?.track else { return }
            // CLA-318: a report that came before its song shows now; any other report goes.
            audioReport = current != nil && audioReportAhead?.track == current?.track ? audioReportAhead : nil
            audioReportAhead = nil
        }
    }
    /// What `current` showed before the newest load, so a load that fails can show it again.
    public var beforeLoad: BeforeLoad?
    /// A load started and the engine did not report it yet. A new load then keeps `beforeLoad`.
    public var loadPending = false
    /// CLA-353: when the song that starts now was asked for (the reducer's clock), on the phone
    /// only (`Features.playKeepsStart`). Nil once its time moved, it failed, it paused or it
    /// stopped. Memory only: never saved.
    public var startAskedAt: Double?
    /// Library sync fix B: an Apple Music pick whose load failed. Play loads it again, with its
    /// list, in place of playing the old queue that `current` shows again. Any other play step
    /// (a new pick, Next, Prev, a seek, Pause, a song change, a stop) forgets it.
    public var failedPick: TrackRef?
    /// CLA-323: the last `.loadFailed` said its load had replaced the old queue
    /// (`LoadFailure.oldSongStopped`), so the old song shows paused and is not loaded.
    public var failStopped = false
    /// Tracks that Spotify played from outside our copy of the list, read one at a time.
    /// Memory only, at most `extraTrackLimit`, the oldest goes first. Emptied at sign-out.
    public var extraTracks: [Track] = []
    /// Track IDs whose read runs or failed in this session, so each is read only once.
    public var trackReads: Set<String> = []
    /// CLA-170: the reads in `trackReads` that have not answered yet, with when each was asked.
    /// A read silent for `readWait` seconds is dropped here by `.tick` (a late answer still applies).
    public var readsPending: [String: Double] = [:]
    /// CLA-170: the words of the last current song we knew, kept when Spotify moves on to a song
    /// we do not know yet. Nil when there was none (an adopted song).
    public var heldWords: NowWords?
    /// When each list was last read, by `readKey`. Opening a list older than `staleAfter`
    /// reads it again in the background.
    public var readAt: [String: Double] = [:]
    /// The `readKey`s whose background re-read runs, so each runs once at a time.
    public var refreshing: Set<String> = []
    /// CLA-274 (Codex on #794): the `refreshing` reads that ran when the library changed. Their
    /// answer can be from before the change, so it does not count as fresh: the list reads again.
    public var staleReads: Set<String> = []
    /// Playlists whose tracks are read for the covers, with the token of each read, so each is
    /// read once and a late result from before a logout or reset is ignored.
    public var artReads: [String: Int] = [:]
    /// The token of the last cover read. Kept apart from `tok`, so cover reads do not change list tokens.
    public var artTok = 0
    public var t: Double = 0
    public var isPlaying = false
    public var volume = 60
    /// CLA-168: Spotify's volume while Apple Music is active (then `volume` is the Mac's).
    public var spotifyVolume = 60
    public var shuffle = false
    public var repeatMode = RepeatMode.off
    /// CLA-223: the Songs setting, All by default. It counts only where `words.songsScopeRow` is on.
    public var songsScope = SongsScope.all { didSet { albumLists = AlbumListCache() } }
    public var skin = Skin.pocket
    /// The classic's color: Black by default (Jason 15:33 JST 11-22). `Settings` keeps Silver
    /// for a Mac set up before. Only Black or Silver (`DeviceBody.classic.colors`).
    public var deviceColor = DeviceColor.black
    /// CLA-196: the test flag `body.on` (UserDefaults, read only). Off: the classic only.
    public var bodyOn = false
    /// CLA-196: the Body setting, and the color while the body is the Nano. They count only
    /// with `bodyOn`. The device has one color (Jason 01:22 JST 12-04): with the flag on,
    /// on the Nano `deviceColor` is `nanoColor.onClassic`, and on the Classic both are the same.
    /// Change the body with `setBody(_:)`, so the color rule holds.
    public var body = DeviceBody.classic
    public var nanoColor = DeviceColor.black  // CLA-196 (Jason 01:29 JST 12-04): the Nano starts Black
    public var clicker = true
    /// CLA-224: the lock screen card while music plays (iPhone only, `Features.lockScreen`). Off by
    /// default since CLA-357 (Jason 12:01 JST 12-17); a saved value stays.
    public var lockScreen = false
    /// CLA-272: the Audio Quality setting: Now Playing shows the quality mark (iPhone only,
    /// `Features.audioBadge`). Show by default.
    public var audioQuality = true
    /// The Dark Mode setting (iPhone only, `Features.darkMode`). Auto for everyone (Jason "ok"
    /// 21:01 JST 12-26). The screens take it through `screenLook(systemDark:)`.
    public var darkMode = DarkMode.auto
    /// The iPhone's own look, as the app last saw it in front (`.systemLook`). Memory only.
    public internal(set) var systemDark = false
    /// CLA-406: turns `Features.artistAlbums` off. Only tests set it.
    public var artistAlbumsOff = false
    /// #1473: turns `Features.letterLists` off. Only tests set it.
    public var letterListsOff = false
    /// CLA-455 (Jason "Build it" 15:03 JST 12-31): the hold switch on the iPhone's body is On
    /// (`.setHold`): touches do nothing (`Action.holdRefuses`), and the screen follows `keepAwake(at:)`
    /// and `darkDue(at:)`. Memory only: off after each app start. Never on the Mac.
    public var hold = false
    /// CLA-455: Settings, Wheel, Hold Switch: Show or Hide (`Features.holdSwitch`). Show by default.
    public var holdSwitchShown = true
    /// CLA-455: one more for each touch that hold refused, so the padlock blinks once. Memory only.
    public var lockedTouches = 0
    /// CLA-466: when the first of two taps in a row on the switch came (`HoldTap`). Memory only.
    var holdTapAt: Double?
    /// CLA-226: when playback last stopped (nil while a song plays). Two minutes after it, the
    /// phone may lock again (`keepAwake(at:)`). Memory only.
    public var playStoppedAt: Double?
    /// CLA-226: the myPod screen is dark (`darkDue`). Memory only.
    public var backlightDark = false
    /// CLA-360: the drawn screen's brightness on the iPhone, 0 to 100 in steps of 5 (the wheel on
    /// `Screen.brightness`). 100 (the default) is today's look. Never below 100 on the Mac.
    public var brightness = 100
    /// The iPhone's Wheel setting (`Features.wheelColor`). Black (the default) is today's wheel;
    /// always Black on the Mac.
    public var wheelColor = WheelColor.black
    /// The iPhone's build (`Features.bodyBuild`). Invisible (the default) is today's device. The
    /// Body list sets it. The skin draws `shownBuild`.
    public var bodyBuild = BodyBuild.invisible
    /// The person's own build, which Custom shows. Kept while another build shows.
    public var custom = CustomBody()
    /// CLA-408: turns `Features.bodyBuild` off. Only tests set it.
    public var bodyBuildOff = false
    /// #1425: turns `Features.listFirst` off. Only tests set it.
    public var listFirstOff = false
    /// The iPhone's Haptics setting (`Features.haptics`). Light (the default) is today's taps;
    /// always Light on the Mac, which keeps its Clicker for the sound and the tap.
    public var haptics = HapticsLevel.light
    /// CLA-226: the last touch (an input, a wake, the app's return or start), for the dark clock.
    /// Not `lastInputAt`, which the idle jump to Now Playing starts again.
    public var lastTouchAt = 0.0
    /// CLA-226: the app is in front (`.appInactive`, `.appActive`).
    public var appFront = true
    /// CLA-272: the engine's last quality report (`AppState.audioBadge`). Memory only.
    public var audioReport: AudioBadgeReport?
    /// CLA-318: a report for a song that is not current yet (the engine reports each quality
    /// once, and it can come before the song change). It shows if that song is the next current
    /// one. Memory only.
    public var audioReportAhead: AudioBadgeReport?
    /// CLA-220: the Cover Flow setting. It counts only where `words.coverFlowPlaylists` is on.
    public var coverFlowShows = CoverFlowShows.all { didSet { albumLists = AlbumListCache() } }
    /// CLA-259: the Artists setting, My songs by default. It counts only with `artistsOpenPopular`.
    public var artistShows = ArtistShows.mySongs
    /// CLA-259: the account can play catalog songs. False after a login with no subscription
    /// (the iPhone, CLA-253): then the Artists row hides and artists open as My songs, while the
    /// saved setting stays. Memory only; each login sets it again.
    public var catalogPlays = true
    /// Card AN.1 (CLA-43): the menu bar icon shows. On by default, as in `Settings`.
    public var menuBar = true
    /// The music service that plays and that the lists come from (CLA-103). Spotify by default.
    public var service = MusicService.spotify
    /// CLA-183: the `search.on` test switch: the main menu has a Search row.
    public var searchOn = false
    /// CLA-183, card CS: what Search shows, on the heap (`SearchState`), so AppState grows by
    /// one pointer only. Each byte of AppState costs about 140 bytes of the reducer's debug stack
    /// frame, which is near the 512 KB of a macOS test thread.
    var searchBox = Heap(SearchState())
    /// CLA-202: the launch read-ahead (`Features.readAhead`, `readAheads`), on the heap as Search's.
    var readAheadBox = Heap(ReadAheadState())
    /// CLA-331: the last run's song coming back (`ResumeState`), on the heap as Search's.
    var resumeBox = Heap(ResumeState())
    /// CLA-367 PR 3: the cover IDs remembered from the last launches (`RememberedCoverIDs`), on
    /// the heap as Search's.
    var coverIDsBox = Heap(RememberedCoverIDs())
    /// #1425: the first reads whose covers still come (`CoverReads`), on the heap as Search's.
    var coverReadsBox = Heap(CoverReads())
    /// When About opened (card BF). Its scroll bar shows from 0.3 s after (change 207).
    public var aboutAt: Double = 0
    /// #1360: whether the person got the app before `Founder.cutoff` (`.appFirstGot`), or nil
    /// while not known. In memory only.
    public var founderNow: Bool?
    /// #1360: `founderNow` as it was when About opened: About decides once, so no row moves
    /// when the answer comes while it shows.
    public var aboutFounder = false
    /// About is one page that scrolls 3 wheel steps (card BS, changes 294 and 295; card BF.2).
    /// Its step is the frame's `off`. Each stop ends on a whole row. At step 1 the Status row is
    /// selected when it opens; from step 2 Licenses is selected, and a press opens Licenses.
    /// Card CC (change 370): the Version row shows at step 0, so there is one step less.
    public static let aboutSteps = 3, aboutStatusStep = 1, aboutLicensesStep = 2
    /// The last step of About here: `aboutSteps` on the Mac; one less on the iPhone, which has no
    /// Third-Party Licenses row (`Features.licenses`), so its end follows the Status row.
    public var aboutLastStep: Int { features.licenses ? Self.aboutSteps : Self.aboutSteps - 1 }

    /// CLA-141, card BF.2: About's Status row. In memory only: the app saves no email.
    public var aboutStatus: AboutStatus {
        guard activated else { return .notActivated }
        if case .active(let info) = activation { return .activated(info) }
        return .activated(nil)
    }
    /// The row at `aboutStatusStep` opens something: Activation, or on the phone a new mail (card CX).
    public var aboutStatusOpens: Bool { features.mailReport || aboutStatus.opens }
    /// When the capybara's last wave started: 0.35 s after About opens, and on a press or a
    /// wake (change 210). The tagline's glint starts with it (change 209).
    public var aboutWaveAt: Double = 0
    /// When the person's last input came (`Action.isUserInput`), for the iPhone's idle jump to
    /// Now Playing (`idleNowDue`).
    public var lastInputAt: Double = 0
    /// The last About input that restarted the idle clock, and the pose at that moment.
    public var aboutIdleAt: Double = 0
    public var aboutIdleHold = AboutPoseNow(pose: .stand, since: 0, from: .stand, cut: true)
    /// nil when the Mac has no battery, or before the app reads it.
    public var battery: Battery?
    public var nowMode = NowMode.volume
    /// When the volume bar hides, or when a scrub, shuffle or repeat slider goes back to the
    /// progress bar. 0 when nothing is timed.
    public var overlayUntil: Double = 0
    /// When a list's scroll bar fades out: `scrollBarTime` after the last wheel step on a
    /// list or the last screen change. 0 when the bar is hidden.
    public var scrollUntil: Double = 0
    /// Counts screen changes, so a skin can slide the new screen in. `navForward` is true when
    /// a screen opened, false on a way back.
    public var navSeq = 0
    public var navForward = true
    /// Counts the moves between a half screen (`isHalf`) and a full one, and to and from Hello.
    /// On those, a skin pushes the whole screen, with its title bar; on other moves only the
    /// content slides.
    public var wholeSeq = 0
    /// CLA-375 part 2: `navSeq` when `wholeSeq` last changed: the move the whole screen came in
    /// with. A screen still coming in when the next move starts keeps that move's place.
    public var wholeCame = 0
    /// How the last screen change moves, so a skin can draw it (Round 9, cards AE, AF, AH).
    public var navMove = NavMove.push
    /// Quick wheel steps on a list move more rows.
    public var wheelSpeed = WheelSpeed()
    /// The album that Cover Flow showed last, so it opens there again when nothing plays.
    public var coverFlowAlbum: String?
    /// CLA-257: the cover tap that waits for its `.nowCoverFly`, and the counter of its tokens.
    var coverTap: CoverTap?
    var tapTok = 0
    /// CLA-257: the song that the panel of a cover tap selects when its read comes in.
    var panelSong: PanelSong?
    /// CLA-306: the finger on the iPhone's Cover Flow strip, on the heap as Search's: a coast is
    /// about 70 bytes, and each byte of AppState adds to the reducer's debug stack frame (macOS
    /// test threads crashed with signal 10 when these were inline).
    var flowBox = Heap(FlowState())
    /// CLA-365: the phone's offline state (`PhoneOffline`), on the heap as `flowBox`. The lists
    /// are made again when the filter they show changes.
    /// The iPhone first run's flow (`FirstRunFlow`). Not saved.
    var firstRunBox = Heap(FirstRunFlow())
    var offlineBox = Heap(PhoneOffline()) {
        didSet { if oldValue.value.filter != offlineBox.value.filter { albumLists = AlbumListCache() } }
    }
    /// The times of the last wheel steps on Cover Flow, or on a list of `letterList` (#1473), at most `features.fastSpin.steps`.
    public var coverFlowSteps: [Double] = []
    /// While Cover Flow, or a list of `letterList` (#1473), shows the big letter: each wheel step jumps to the next or previous
    /// letter. 0 when the letter is hidden.
    public var letterUntil: Double = 0
    public var toast = ""
    public var toastUntil: Double = 0
    /// The first-time hint that shows now (Round 14 card BA): its wheel label glows from
    /// `hintAt`, and after `hintTipAfter` its tip shows (`hintTip`). nil when none shows.
    /// Only one shows at a time.
    public var hint: Hint?
    public var hintAt: Double = 0
    public var hintTip = false
    /// The hints that ended for good: their action was done, or their tip showed in full.
    /// Saved with the settings.
    public var hintsDone: Set<Hint> = []
    /// A status toast that came while a hint showed. It shows when the hint ends.
    public var heldToast = ""
    /// The tip comes after 3 glow pulses of 2.4 s (change 195), and stays for at most 10 s.
    public static let hintTipAfter = 7.2, hintTipTime = 10.0
    /// The play/pause and next hints wait until a song has played this many seconds on Now
    /// Playing (changes 176 and 177).
    public static let hintPlayTime = 10.0
    /// `navSeq` when the play/pause hint ended. The next hint waits for a later visit to Now
    /// Playing (change 177). -1 before.
    public var hintPlaySeq = -1
    /// The first-run hints (card BA.2, change 238): a queue of Play, Next and MENU. It starts
    /// at "You’re all set" after the first setup and runs until all three are done. Saved.
    public var tourOn = false
    /// How many times other input hid each tour hint while its words showed. At
    /// `tourHideMax` that hint is done. Saved.
    public var tourHides: [Hint: Int] = [:]
    /// The last input. A tour hint shows after `tourRest` with no input, on its screen.
    public var tourRestAt: Double = 0
    public static let tourTipAfter = 2.4, tourRest = 3.0, tourHideMax = 3
    public var offline = false
    /// CLA-202: the device (`Platform`). Not in `settings`; `.reset` keeps it.
    public internal(set) var platform = Platform.mac
    /// #809: the store has a `LibraryWriter` (only the iPhone gives one). The store sets it;
    /// `.reset` keeps it.
    public internal(set) var hasLibraryWriter = false
    /// iPhone Duo outer display: the shape of the app's window (`.screenShape`). Short: two-line
    /// lists show 5 rows (`Features.twoLineRows`). Not saved; a reset keeps it.
    public internal(set) var phoneScreen = PhoneScreen.tall
    /// #1170: the Duo inner display's album screen, kept on the heap (CLA-350: the state's size).
    var innerBox = Heap(InnerAlbums())
    public internal(set) var inner: InnerAlbums {
        get { innerBox.value }
        set { innerBox.value = newValue }
    }
    /// CLA-320: the songs whose add runs now, each with true once its "Added to Library" showed
    /// (`.libraryAddStarted`). A second hold of such a song starts no second add.
    public var addsRunning: [String: Bool] = [:]

    public init() {}

    /// Paid flow: this launch build counts played songs. Paid Macs and seat Macs (`activated`)
    /// never count.
    /// The Mac App Store version: the pay screen's Restore line is its row 1 ("Join myPod" is row 0).
    public static let payRestoreRow = 1

    /// CLA-303: how long before the first cover of a set comes back the next set starts: the
    /// fade, and a margin for the app's 250 ms ticker, so the next set fades in over the last
    /// cover as a normal turn does.
    static let artLead = mainArtFade + 0.3

    /// CLA-202: Cover Flow draws the large cover for the albums within this many places of the
    /// middle one (`CoverFlowStrip.largeNear`).
    public static let coverFlowLargeNear = 2

    /// The small covers on each side of the middle that `CoverFlowStrip` draws.
    public static let coverFlowSmallNear = 7

    /// CLA-308: how many places on each side of the middle the phone's cover loader reads
    /// Cover Flow's small covers ahead, so a fast spin finds them in memory. Only the
    /// `coverFlowSmallNear` nearest are drawn.
    public static let coverFlowPreloadNear = 30

}

/// A first-time hint (Round 14 card BA). Each shows once in Clasify's life.
public enum Hint: String, CaseIterable, Sendable {
    /// Change 139: on the first list opened from the main menu, until the first MENU press.
    case menu
    /// Change 176: on Now Playing, after the first song played 10 s, until the first play/pause press.
    case playPause
    /// Change 177: after the play/pause hint, on a later visit to Now Playing, until the first next press.
    case next
    /// The first-run hints (card BA.2, change 238), a queue after the first setup: Play on the
    /// main menu, then Previous or Next on Now Playing, then MENU. In `hintsDone`: that step is
    /// done. Other input only hides the hint (see `AppState.tour`).
    case tourPlay = "tour.play", tourNext = "tour.next", tourMenu = "tour.menu"
    /// CLA-163, card CE.1, only with the hints trial on, last: the menu bar icon glows until
    /// its first click. It has no look on the device: the app draws it in the icon.
    case tourMenuBar = "tour.menuBar"
    /// CLA-163, card CE.1, only with the hints trial on, after MENU: the ⌘ key and "Hold ⌘ and
    /// drag to turn" under the device, until the first ⌘ turn (`Action.deviceTurned`). The app
    /// draws it in its own window.
    case tourTurn = "tour.turn"

    public var isTour: Bool { self == .tourPlay || self == .tourNext || self == .tourMenu || self == .tourMenuBar || self == .tourTurn }
    /// The hint shows on the device: a wheel label and words. Not the menu bar and turn hints.
    public var onDevice: Bool { self != .tourMenuBar && self != .tourTurn }
}

extension Track {
    /// The Songs list's order (card BN): by title in `Playlist.nameOrder`; equal titles keep
    /// their order. The `Library` gives `Playlist.songsID` in this order, so the list and the
    /// player's queue match.
    public static func titleOrder(_ tracks: [Track]) -> [Track] {
        Playlist.byName(tracks, \.title)  // reads off main, PR 1: one key per song
    }

    /// One artist's songs (card BN): by album name in `Playlist.nameOrder`, then disc, then
    /// track number; songs with no number keep their order after the numbered ones.
    public static func artistOrder(_ tracks: [Track]) -> [Track] {
        // Reads off main, PR 1: one key per song. Equal albums: disc, then track number, then their order.
        Playlist.byName(tracks, { $0.album?.name ?? "" }) { a, b in
            (a.disc ?? 1, a.number ?? Int.max) < (b.disc ?? 1, b.number ?? Int.max)
        }
    }
}

extension Row {
    /// CLA-183: the row of one Search result.
    init(_ result: Search.Result) {
        switch result.kind {
        case .artist: self = .artist(result.id)
        case .album: self = .album(result.id)
        case .playlist: self = .playlist(result.id)
        case .song: self = .foundSong(result.id, list: result.list ?? Playlist.libraryID)
        }
    }
}

extension AppState {
    /// CLA-183: library data arrived while Search is open, and the index can be made again
    /// (`Search.rebuildWait`). The app sends `.tick` then.
    public func searchIndexDue(at now: Double) -> Bool {
        searchBox.value.stale && searchIndex != nil && now - searchBox.value.builtAt >= Search.rebuildWait
    }
}

extension Search {
    /// CLA-183, card CS: the letter strip under Search's list, as decor.
    public static let stripLetters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
    /// The strip's letter: the last typed character that is on the strip (é shows E), else A.
    public static func stripIndex(_ query: String) -> Int {
        for c in query.reversed() {
            if let base = fold(String(c)).uppercased().first, let i = stripLetters.firstIndex(of: base) { return i }
        }
        return 0
    }
    /// CTO on #457: the shortest time between two makes of the index while reads arrive, in
    /// seconds. One make takes about 0.26 s on 10,000 songs in a debug build.
    public static let rebuildWait = 1.0
    /// CLA-183: the longest query, in characters.
    public static let maxQuery = 40
    /// A key that types on Search: a letter (also é, ñ, ü), a number or a space. Input methods
    /// (Japanese, Chinese, Korean) are a known limit: the device takes keys, not a text field.
    public static func types(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == " " }
}

/// CLA-202: the launch read-ahead's state (`readAheads`).
struct ReadAheadState: Equatable, Sendable {
    /// The list that the read-ahead waits on: a list ID, or the read key of the playlist list or the artists.
    var reading: String?
    /// The lists whose read-ahead failed. Not tried again until the next sign-in or launch.
    var skipped: Set<String> = []
    /// CLA-335: the All list, read at launch together with Albums (not the `reading` key).
    /// When its read ends with no list, it is skipped too.
    var alongside: String?
    /// #1463: the token of the main menu's own Albums read that the launch reads joined.
    var joined: Int?
    /// #1463: the first playlist list and the All list started together, and the list is not in yet.
    var listWithAll = false
}

/// CLA-183: Search's part of AppState.
struct SearchState: Equatable, Sendable {
    var query = ""
    var results: [Search.Result] = []
    var picked = false
    var index: Search.Index?
    /// The list that Search's quiet read waits on (`searchReads`): a list ID, or the read key of
    /// the playlist list or the artists. It stays set after Search closes, until the answer.
    var reading: String?
    /// The lists whose quiet read failed while Search is open. Cleared when it closes.
    var skipped: Set<String> = []
    /// When `index` was made, and whether library data arrived after that.
    var builtAt: Double = 0, stale = false
}

/// CLA-306: the Cover Flow finger's state (`AppState.flowGesture`), kept on the heap.
struct FlowState: Equatable, Sendable {
    var gesture: FlowGesture?
    var token = 0
    var caught = false
    /// CLA-369: the direction of the last Cover Flow wheel step (-1 or 1; 0 before one).
    var stepSign = 0
    /// #1491: the wheel steps toward the next letter (`AppState.letterSteps`).
    var letterSteps = 0
    /// CLA-370: the thumb's follow of the strip (`AppState.wheelFollow`).
    var follow: WheelFollow?
}

/// A value kept on the heap, so the struct that holds it stays one pointer bigger only.
indirect enum Heap<Value: Equatable & Sendable>: Equatable, Sendable {
    case boxed(Value)
    init(_ value: Value) { self = .boxed(value) }
    var value: Value {
        get { switch self { case .boxed(let v): v } }
        set { self = .boxed(newValue) }
    }
}

/// CLA-203: one launch's play use, for `app_closed`. Counts only; no names or IDs.
public struct LaunchUse: Equatable, Sendable {
    /// Starts of the music and stops of it, by any way (a loss of control and the quit are not
    /// pauses); myPod Next and Prev presses on a song.
    public var plays = 0, pauses = 0, skips = 0
    /// The longest time from a stop (any cause) to the next start, in seconds, and the open one.
    public var longestPause = 0.0, pausedAt: Double?
    /// Losses of control (`control_lost`) while music played, and while it was paused.
    public var stopsPlaying = 0, stopsPaused = 0
    /// Seconds of music that the Spotify app on this Mac played outside myPod (`.outsideMusic`).
    public var outsideSeconds = 0.0
    /// The last action was a `.playbackFailed` that stopped the music, counted as a pause. Apple
    /// Music sends its `.controlLost` just after; that loss takes the pause back.
    var lastFailStop = false

    public init() {}
}

/// Paid flow: a mark in the free count of a Mac that was joined: "locked." (a refund or a
/// replaced Mac) or "out." (Sign out). It makes the pay screen ask the Mac to join again.
func isRejoinMark(_ id: String) -> Bool { id.hasPrefix("locked.") || id.hasPrefix("out.") }

/// CLA-202: one main menu cover from the last session: only its addresses on Apple's image
/// server, nothing else of the song.
public struct RememberedCover: Equatable, Sendable, Codable {
    public var coverID: String
    public var largeCoverID: String?
    public init(coverID: String, largeCoverID: String? = nil) {
        self.coverID = coverID
        self.largeCoverID = largeCoverID
    }
    /// Both addresses are covers that `CoverDisk` keeps.
    var allowed: Bool { CoverDisk.keeps(coverID) && (largeCoverID.map(CoverDisk.keeps) ?? true) }
    /// A stand-in track that carries only the covers, for `mainArt`.
    var track: Track {
        Track(id: "remembered:" + coverID, title: "", artist: "", duration: 0, coverID: coverID, largeCoverID: largeCoverID)
    }
}

/// CLA-257: a cover tap's first step: its token, and the stack and song it left, so its
/// `.nowCoverFly` acts only when nothing changed since.
struct CoverTap: Equatable, Sendable {
    let token: Int
    var stack: [Frame]
    let current: TrackRef
}

/// CLA-257: the song that a cover tap's panel selects when the panel's read comes in.
struct PanelSong: Equatable, Sendable {
    let album: String
    let song: Track
}

/// CLA-278: at most this many MENU steps for one held MENU. A stack is never this deep; the cap
/// only keeps a step that changes nothing from looping.
let holdHomeSteps = 20

extension AppState {
    /// CLA-278: screens where a held MENU does not go to the main menu but is one MENU: their
    /// MENU cancels a step of a flow, or does nothing at all: pay, the login steps (also a login after a service switch), Activate,
    /// Premium, the Spotify app card, the music pick, access off and the ended beta.
    static let holdStays: [Screen] = [
        .pay, .login, .auth, .loginFailed, .loggedIn, .yourMusic, .activate, .premium, .spotifyApp, .pickMusic, .accessOff, .betaEnded,
    ]

    /// CLA-278: whether a held MENU goes back to the main menu now: setup is done, the main menu
    /// is at the bottom of the stack and does not show yet, and the top screen is not one of
    /// `holdStays`.
    public var holdsHome: Bool {
        setupDone && stack.count > 1 && stack.first?.screen == .main && !Self.holdStays.contains(top.screen)
    }
}

extension AppState {
    /// #809: whether the center key holds now (`ClickWheel.holdsCenter`): on the iPhone
    /// (`Features.libraryAdd`) with its library writer, on Now Playing, on Apple Music, with a
    /// song. Everywhere else the center is a button only, as before.
    public var centerHoldAdds: Bool {
        features.libraryAdd && hasLibraryWriter && top.screen == .now && service == .appleMusic && current != nil
    }
}
