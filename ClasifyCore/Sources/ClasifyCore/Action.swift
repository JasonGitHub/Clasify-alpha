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
    /// CLA-370: the thumb on the phone's wheel while Cover Flow follows it (`AppState.wheelFollows`):
    /// `turned` is the turn's angle in degrees since it started (+ clockwise, toward the last
    /// album). It comes in place of `.wheel`, from the moment a press becomes a turn. A new turn
    /// starts from 0 again. `.wheelFollowEnd` is the thumb's lift: the strip glides to its middle cover.
    case wheelFollow(turned: Double), wheelFollowEnd
    /// #1491: the thumb on the iPhone's wheel while the big letter shows (`AppState.lettersFollowThumb`).
    /// It only sets when the letter ends. The turn itself comes as `.wheel` or `.wheelFollow`.
    case wheelThumb(LetterThumb.Touch)
    /// CLA-183, card CS: a key typed on Search (a letter, a number or a space), and Delete
    /// there. On other screens they do nothing.
    case searchType(Character), searchDelete
    case tick  // drives toast and overlay timers
    /// CLA-226: Keep Screen On. The first touch on the dark screen: it only lights the screen.
    case wake
    /// CLA-226: a finger came down anywhere on the lit phone screen, on a control or not. It
    /// starts the 20 s to dark again and does nothing else.
    case touchDown
    /// CLA-455: the hold switch on the iPhone's body reached On (true) or Off (false). The phone only.
    case setHold(Bool)
    /// CLA-466: a tap on the hold switch ended (`HoldTap`), and a slide on it began, once for each touch.
    case holdTap, holdSlide
    /// CLA-455: a touch came on a control while hold is on (`HoldGate`): it only counts.
    case lockedTouch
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
    /// CLA-367 PR 3: the iPhone's cover IDs from the last launches (`CoverIDFile`), so songs
    /// read with no network keep their covers. A song in a read list whose cover the read could
    /// not find (`Track.coverUnknown`) takes its remembered one now; a cover ID a read found wins.
    case coverIDsRemembered(CoverIDTable)
    /// #1425 (`Features.listFirst`): the covers of a first read that gave its names before them.
    case coversFound(CoverLanding)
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
    /// CLA-365: the phone's network path (`NWPathMonitor`): true satisfied. A change counts
    /// after it held `AppState.offlineWait` (on `.tick`). The phone only; the Mac sends `.offline`.
    case networkPath(satisfied: Bool)
    /// CLA-365: the downloaded-only library read ended: its set, or nil when it failed (the last
    /// set stays). Offline, the lists show these songs only.
    case downloadedRead(DownloadedSet?)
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
    /// #1360: the first download date StoreKit gave at launch (verified only), and whether it came
    /// from Apple's sandbox (TestFlight, development builds); nil when not known (an error, no
    /// network and no cache, unverified). Sets `founderNow`; About takes it at its next open.
    case appFirstGot(Date?, sandbox: Bool)
    /// iPhone Duo outer display (Jason's BUILD OK 01:00 JST 12-23): the app's window has this
    /// shape (`PhoneScreen.shape`), at launch and after each size change (a fold). The phone
    /// only: on the Mac it does nothing. Not saved.
    case screenShape(PhoneScreen)
    /// The iPhone turned Dark Mode on or off, or the app read it at launch (`systemDark`). The
    /// screens read the iPhone's look themselves; this is for what the app sends out, such as the
    /// lock screen card (`cardLook`). Only in front, and the phone only. Not saved.
    case systemLook(dark: Bool)
    /// #1170, the Duo inner display's album screen: a tap on the open album's cover or beside it
    /// closes it; the finger on the song page (`progress` 1 open to 0 closed) and its lift (its
    /// speed, a second); a tap on song row `row` of the open album plays it with no Now Playing;
    /// the bar's Play with nothing played (the middle album's first song); a tap on the bar's song.
    case albumClose, pageDrag(progress: Double), pageLift(velocity: Double), songTap(row: Int), barPlay, barSongTap
    /// #1256 (Jason's BUILD OK 00:31 JST 12-24): a finger on the bar's progress line. `fraction`:
    /// how far it moved since it came down, in line widths (+ = right, later in the song); the
    /// place moves from the song's place by that share of the song. The lift moves the music
    /// there once; a touch the system cancels ends it with no move.
    case lineDrag(fraction: Double), lineLift, lineCancel
    /// #1170: the inner display's "Open Apple Music" button (No Albums Yet).
    case openMusicApp
    /// #1265: the inner display's "Open Settings" button (Access Is Off): what that row does on
    /// the outer display's Access Is Off screen (`.openPrivacy`).
    case openSettings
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
    /// CLA-323: `stopped` is true when the failed load had already replaced the old queue, so
    /// the old song no longer plays (`LoadFailure.oldSongStopped`); it then shows paused.
    /// Only Apple Music sends true.
    case loadFailed(String, generation: Int, stopped: Bool = false)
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
    /// The iPhone first run: the albums of the small read at Allow (`Effect.firstRunCovers`), their
    /// covers and keys, for the tiles that write "Music". Empty when the read failed or found none.
    /// `albums`: the library albums the read counted, at most the limit (0: not counted), so the
    /// tile places are those of the whole library also when only some covers came (CTO, #1038).
    case firstRunCovers([FirstRunAlbum], albums: Int = 0)
    /// Covers flow: the first main menu's covers (`Effect.firstRunMenuCovers`) are on disk, or
    /// their loads failed. Part of the first run's "ready".
    case firstRunMenuCoversLoaded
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
    /// The iPhone first run: read the first `limit` library albums' covers, for the tiles only
    /// (`Library.firstRunCovers`). The result comes back as `.firstRunCovers`.
    case firstRunCovers(limit: Int)
    /// Covers flow: load the first main menu's covers to the disk cache (the iPhone's
    /// `ArtworkLoader`); `.firstRunMenuCoversLoaded` comes back when they are in or failed.
    case firstRunMenuCovers([String])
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
    /// CLA-438: the last run's song shows paused: the player may get it ready. Nothing plays.
    case prepareAtOpen(trackID: String, context: String?, at: Double?)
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
    /// #1170: open the Apple Music app; with no Music app on the phone, its App Store page.
    case openMusicApp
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
