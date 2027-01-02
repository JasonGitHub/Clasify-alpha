import Foundation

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
/// CLA-353: the longest a song's start holds Play on the phone (`Features.playKeepsStart`).
let startHold = 8.0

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
/// A fast spin in Cover Flow on the Mac: this many wheel steps within `fastSpinTime` seconds
/// show the big letter (card AG). Change 95: 6 steps within 0.4 s, so a normal quick turn does
/// not start it (it was 4 within 0.6 s). The phone: `FastSpin.phone` (CLA-369).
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
    if reduceTakes(&s, action, env) { return [] }
    if case .setHold(let on) = action { return setHold(&s, on, env) }
    let action = s.innerShows && action.isFlow ? action : flowFirst(&s, action, env.now())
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
    reduceAfter(&s, &fx, action, env, before: before, steps: steps, top: top, handOver: handOver)
    return fx
}

/// The actions that `reduce` ends at once, with no run and no effects: true. In its own function,
/// so its debug stack frame is gone while the run goes on (reducer stack limit).
@inline(never) private func reduceTakes(_ s: inout AppState, _ action: Action, _ env: Dependencies) -> Bool {
    // CLA-202: the phone has no menu bar icon and no 3D device. The app never sends these there;
    // if one comes, it changes nothing.
    switch action {
    case .menuBarClick where !s.features.menuBar: return true
    case .view3D where !s.features.views3D, .deviceTurned where !s.features.views3D: return true
    default: break
    }
    // CLA-461: in the dark only the hold switch is alive: a touch on it lights the screen (`.wake`), and
    // any other press, turn or tap changes nothing. The screen is dark only with hold on.
    if s.backlightDark && action.holdRefuses { return true }
    // Both clocks start again, so Now Playing and dark come as after any touch.
    if action == .wake {
        s.backlightDark = false
        (s.lastTouchAt, s.lastInputAt) = (env.now(), env.now())
        return true
    }
    // CLA-455: with hold on, every touch in myPod does nothing but count. The switch still works,
    // and so do the lock card's keys (`.transport`), as the headphones do. The phone shell sends
    // `.lockedTouch` once per touch and drops the rest (`HoldGate`).
    if s.hold && action.holdRefuses {
        s.lockedTouches += 1
        return true
    }
    if action == .touchDown {
        if s.hold { s.lastTouchAt = env.now() }
        return true
    }
    if action == .appInactive {
        s.appFront = false
        s.backlightDark = false
        s.resumeBox.value.playOnRestore = false  // CLA-338: no music starts by itself when the app is back
        return true
    }
    if action == .appActive {
        s.appFront = true
        s.lastTouchAt = env.now()
        return true
    }
    if case .appFirstGot(let date, let sandbox) = action {
        s.founderNow = Founder.decide(firstGot: date, sandbox: sandbox)
        return true
    }
    // CLA-306: a tap on the middle cover is the center press. In its own function, with no
    // second `reduce` call: this frame is near the macOS test stack limit (CLA-187).
    // #1170: on the Duo's inner display the finger's actions move its own strip (`applyInnerFlow`).
    // The wheel's keys are not on that screen; one that still comes (a keyboard, a test) moves
    // no screen under it. The lock card's keys (`.transport`) act on the song as everywhere.
    // Can't Reach's Try Again sends `.select`, the front's retry action. In its own function
    // (`innerDrops(_:)`), out of this frame (stack, #1179).
    if innerDrops(s, action) { return true }
    return false
}

/// CLA-455: the hold switch reached On or Off. On starts Stay On's rules (dark after 20 s,
/// awake for 2 minutes after a stop). A strip that a finger or the thumb still moves comes to
/// rest first, as at its lift: that lift would be refused. In its own function (reducer stack limit).
@inline(never) private func setHold(_ s: inout AppState, _ on: Bool, _ env: Dependencies) -> [Effect] {
    guard s.features.holdSwitch else { return [] }  // never on the Mac
    // A move of the switch is a touch: it lights the dark screen, and the clocks to Now Playing and to
    // the dark screen start again.
    s.backlightDark = false
    (s.lastTouchAt, s.lastInputAt) = (env.now(), env.now())
    guard s.hold != on else { return [] }
    var fx: [Effect] = []
    if on && s.wheelFollow != nil { fx += reduce(&s, .wheelFollowEnd, env) }
    if on, case .drag = s.flowGesture { fx += reduce(&s, .flowLift(velocity: 0), env) }
    s.hold = on
    s.playStoppedAt = on && !s.isPlaying ? env.now() : nil
    return fx
}

/// The steps of `reduce` after the run: the reads, the events and the window. In its own function,
/// so the run does not pay for its debug stack frame (reducer stack limit).
@inline(never) private func reduceAfter(
    _ s: inout AppState, _ fx: inout [Effect], _ action: Action, _ env: Dependencies,
    before: BeforeEvents, steps: BeforeFirstSteps, top: Screen, handOver: Bool
) {
    // #1256 (Codex on #1257): a message or a change that takes the line's finger away (its view
    // goes) ends the drag with no move, so no old place stays on the line.
    if s.inner.line != nil && !s.innerLineCanDrag { s.inner.line = nil }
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
        guard s.albumsHaveAll, s.signedIn, !s.offline else { return }
        readFavoritesForAlbums()  // #1340: first, so `artTok` stays the All read's, as before
        guard s.artReads[all] == nil else { return }
        // Read before: read again when it is old, as a list on screen does (Codex on #756).
        if s.loadedTracks.contains(all) { return refreshIfStale(.tracks(playlist: all)) }
        s.artTok += 1; s.artReads[all] = s.artTok
        fx.append(.readArtTracks(token: s.artTok, playlist: all))
    }
    /// CLA-429: Now Playing opened, and the All list's launch read had failed (`readAheads` does not
    /// try it again): one more try, as Albums and Cover Flow do, so the cover of a song that is only
    /// in Favorite Songs or a playlist takes its tap. A list still in its launch turn is left to it.
    @inline(never) private mutating func retryAllForCover() {
        let all = Playlist.allSongsID
        if s.readAheadBox.value.skipped.contains(all), !s.loadedTracks.contains(all) { readAllForAlbums() }
    }
    /// #1340: Albums and Cover Flow also show the albums of the songs that only Favorite Songs
    /// has (`albumsAllTracks`), so Favorite Songs is read with the All list, quietly, and read
    /// again when it is old, as the All list.
    private mutating func readFavoritesForAlbums() {
        let liked = Playlist.likedSongsID
        guard s.artReads[liked] == nil else { return }
        if s.loadedTracks.contains(liked) { return refreshIfStale(.tracks(playlist: liked)) }
        s.artTok += 1; s.artReads[liked] = s.artTok
        fx.append(.readArtTracks(token: s.artTok, playlist: liked))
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
    /// CLA-398: the held frame is the Cover Flow frame wherever it is in the stack: another
    /// screen (Now Playing) can open over it while it holds, and MENU comes back to it.
    mutating func endCoverFlowHold(atLimit: Bool = false) {
        guard s.coverFlowHoldAt != nil else { return }
        let held = s.stack.lastIndex { $0.screen == .coverFlow }
        if !atLimit, held != nil {
            let all = Playlist.allSongsID
            let forList = s.words.coverFlowPlaylists && s.coverFlowShows == .all
                && !s.playlistsLoaded && s.refreshing.contains(AppState.readKey(.playlists))
            let forAll = s.coverFlowHoldForAll && ((!s.loadedTracks.contains(all) && s.artReads[all] != nil) || s.coverReads.held.contains(all))
            if forList || forAll { return }
        }
        s.coverFlowHoldAt = nil; s.coverFlowHoldForAll = false
        guard let i = held, s.stack[i].loading, s.isLoaded(.coverFlow) else { return }
        s.stack[i].loading = false; s.stack[i].error = false; s.stack[i].failStatus = nil
        placeCoverFlow(at: i)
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
            .flowDrag, .flowLift, .flowTap, .wheelFollow, .wheelFollowEnd, .lineDrag, .lineLift: s.touched = true
        default: break
        }
        switch action {  // CLA-173: another input ends a start that waits on the covers
        case .wheel, .select, .menu, .next, .prev, .toggleShuffle, .cycleRepeat, .nowCoverTap, .flowDrag, .flowLift, .flowTap,
            .wheelFollow, .wheelFollowEnd, .albumClose, .pageDrag, .pageLift, .songTap, .barPlay, .barSongTap:  // #1170: the inner screen's too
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
        case .select: if s.innerShows { innerRetry() } else { applySelect() }  // #1170: Try Again
        case .nowCoverTap: applyCoverTap()
        case .flowDrag, .flowLift, .flowTap, .flowStep: if s.innerShows { applyInnerFlow() } else { applyFlowFinger() }
        case .albumClose, .pageDrag, .pageLift, .songTap, .barPlay, .barSongTap, .openMusicApp, .openSettings: applyInnerAlbum()
        case .lineDrag, .lineLift, .lineCancel: applyLineDrag()
        case .wheelFollow, .wheelFollowEnd: applyWheelFollow()
        case .wheelThumb(let touch): applyWheelThumb(touch)  // #1491
        case .networkPath, .downloadedRead: applyOffline()  // CLA-365
        case .holdTap: applyHoldTap()  // CLA-466
        case .holdSlide: applyHoldSlide()
        case .nowCoverFly, .holdHome: break  // `reduce` makes them MENU
        case .wake, .touchDown, .appInactive, .appActive, .appFirstGot, .setHold, .lockedTouch: break  // CLA-226, #1360, CLA-455: `reduce` takes them
        case .holdCenter:
            // #809: only where the skin lets the center hold. A late hold does nothing.
            guard s.centerHoldAdds, let id = s.current?.track else { break }
            if s.offline || s.isOffline { toast(offlineStart); break }  // CLA-365: never "Added" first
            // CLA-320: the song's add runs: no second add; its "Added to Library" again if it showed.
            if let shown = s.addsRunning[id] {
                if shown { toast(LibraryAdd.added.toast) }
                break
            }
            s.addsRunning[id] = false
            fx.append(.addToLibrary(track: id))
        case .menu, .searchType, .searchDelete, .toggleShuffle, .cycleRepeat, .play, .next, .prev, .transport: applyButtons()
        case .tick, .position, .volumeReported, .audioBadge, .libraryAddEnded, .libraryAddStarted, .trackEnded, .trackChanged, .trackRead, .resumeRead, .adopted, .playbackFailed, .loadFailed: applyPlayback()
        case .artistsLoaded, .readFailed, .libraryCounted, .artistsRefreshed, .playlistsLoaded, .playlistsRefreshed, .activated, .libraryStale, .coversRemembered, .coverIDsRemembered, .coversFound, .tracksRefreshed, .artTracksRead, .tracksLoaded: applyLibrary()
        case .systemLook: applySystemLook()
        case .screenShape: applyScreenShape()  // #1179: out of `applySession` (stack)
        case .launch, .readProgress, .spotifyAppFound, .restored, .notPremium, .authDone, .offline, .batteryChanged, .betaBuild, .libraryWords, .catalogPlays, .accessDenied, .expire, .accountChanged, .menuBarClick, .closeWindow, .deviceTurned, .controlLost, .used, .willQuit, .view3D, .window, .analyticsOn, .hintsTrial, .appProblems, .appStarted, .controlBack, .arrived, .reset, .outsideMusic, .note, .daySend, .inputUsed: applySession()
        case .activation, .joinFailed, .signedOutOfMyPod, .storeOwned, .purchaseEnded, .loginCarriesActivate, .checkActivation, .openKey, .latestBeta: applyAccount()
        case .firstRunCovers(let covers, let count): firstRunCovers(covers, albums: count)
        case .firstRunMenuCoversLoaded: firstRunMenuCoversLoaded()
        }
    }
    /// What `runAfter` compares with: the state's values from before the action.
    fileprivate struct RunBefore {
        let before: (Int, Screen, Bool), arriving: Int?, playHintDone: Bool, tourShown: Hint?
        let wasOverPanel: Bool, wasSignedIn: Bool, rowBefore: Row?, wasOffline: Bool
        let artBefore: (Row?, [Playlist], TrackRef?, Set<String>, [Track], [Track])
        fileprivate let searchBefore: SearchInputs, offlineBefore: Heap<PhoneOffline>
    }
    /// The action, between its two parts. Each part has its own function, so `apply`, the deepest
    /// call, does not pay for their debug stack frames (reducer stack limit).
    mutating func run() -> [Effect] {
        guard let was = runBefore() else { return [] }
        apply()
        runAfter(was)
        return fx
    }
    /// Nil: the device takes no input now, so the action does nothing.
    @inline(never) fileprivate mutating func runBefore() -> RunBefore? {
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
                .flowDrag, .flowLift, .flowTap, .flowStep, .wheelFollow, .wheelFollowEnd: return nil
            default: break
            }
        }
        let wasOverPanel = s.nowOverPanel || s.nowOverCovers
        let wasSignedIn = s.signedIn
        let rowBefore = s.halfRow
        let wasOffline = s.offline
        let artBefore = (s.artRow, s.library, s.current, s.loadedTracks, s.extraTracks, s.mainArt)  // copies share storage, so this is cheap
        let searchBefore = SearchInputs(s)
        offlineLate()  // CLA-365 Q8: a cut read's late answer
        let offlineBefore = s.offlineBox  // CLA-365
        return RunBefore(
            before: before, arriving: arriving, playHintDone: playHintDone, tourShown: tourShown,
            wasOverPanel: wasOverPanel, wasSignedIn: wasSignedIn, rowBefore: rowBefore, wasOffline: wasOffline,
            artBefore: artBefore, searchBefore: searchBefore, offlineBefore: offlineBefore)
    }
    /// Everything that follows an action: the reads, the slide, the covers and the hints.
    @inline(never) fileprivate mutating func runAfter(_ was: RunBefore) {
        let (before, artBefore) = (was.before, was.artBefore)
        searchAfter(&s, was.searchBefore, now: now)
        offlineAfter(was.offlineBefore)
        if s.phoneScreen == .wide { innerReadIfNeeded() }  // its own frame (@inline(never))  // #1170: the inner screen's albums
        localMenuReads(was)
        // The iPhone's idle jump: Now Playing opens over the screen that shows. The slide below
        // gives it the built way there (a push, or the built cover fly from Cover Flow).
        // CLA-226: the dark clock runs only while hold is on, so the state is as before when it is off.
        if s.hold && (action.isUserInput || action == .launch) { s.lastTouchAt = now }
        if action.isUserInput { s.lastInputAt = now }
        // CLA-226: the clock of the 2 minute rule. It starts at the first action with no song playing.
        // CLA-226: the stop clock runs only while hold is on, so the state is as before when it is off.
        if s.isPlaying || !s.hold { s.playStoppedAt = nil } else if s.playStoppedAt == nil { s.playStoppedAt = now }
        if case .tick = action, s.idleNowDue(at: now) {
            s.stack.append(Frame(screen: .now)); s.nowMode = .volume
            s.lastInputAt = now  // MENU back gives a new full wait
        }
        // CLA-226: 20 s with no touch, the screen goes dark; it lights when it may no longer stay dark.
        if case .tick = action { innerSongsLong(); innerEarlyRead() }  // #1259
        if case .tick = action {
            if s.darkDue(at: now) { s.backlightDark = true } else if s.litDue(at: now) { s.backlightDark = false }
        }
        if s.localEmpty && s.signedIn && s.stack.count == 1 && top.screen == .main { s.stack = [Frame(screen: .noSongs)] }
        if top.screen == .noSongs && !s.localEmpty { s.stack = [Frame(screen: .main)] }
        slideAfter(was)
        if top.screen == .now && before.1 != .now { retryAllForCover() }  // CLA-429
        letterAfter(before.1)  // #1473
        // A list shows its scroll bar for a moment when it appears: on a new screen, or when its
        // load ends. A reset starts with no bar.
        let listShows = top.screen.isList && !top.loading && !top.error
        if case .reset = action {} else if listShows && (s.stack.count, top.screen, top.loading) != before {
            s.scrollUntil = now + scrollBarTime
        }
        halfCoversAfter(was)
        // CLA-303: the main menu's covers change set after each loop of `MainArt`.
        if case .reset = action {} else {
            let opened = before.1 != top.screen || before.0 != s.stack.count
            let env = self.env  // CLA-350: the seed closure reads this copy, not `self` while `s` changes
            s.armArtLoop(now: now, restarted: (opened && top.screen == .main) || s.mainArt != artBefore.5, seed: { env.random(1 << 30) })
        }
        firstRunAskMenuCovers()  // covers flow: the first main menu's covers load before it shows
        // The bar for the playing track comes and goes, so keep the selection in the rows that show.
        if top.screen.isList { top.off = clamp(top.off, top.sel - s.shownRows + 1, top.sel) }
        if case .reset = action {} else { tourAfter(was) }
        if case .reset = action {} else { hintsAfter(was) }
    }

    /// On This Mac: the reads when its main menu opens.
    @inline(never) private mutating func localMenuReads(_ was: RunBefore) {
        let (before, wasSignedIn) = (was.before, was.wasSignedIn)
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
    }

    /// The slide or the fly between the screen before the action and the one after it.
    @inline(never) private mutating func slideAfter(_ was: RunBefore) {
        let (before, arriving, wasOverPanel, wasSignedIn) = (was.before, was.arriving, was.wasOverPanel, was.wasSignedIn)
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
            if whole { s.wholeSeq += 1; s.wholeCame = s.navSeq }
            // The cover flies only to and from a Now Playing that shows the panel's album, or the
            // middle album of the covers (card CI).
            let fly = before.1 == .now ? wasOverPanel : s.nowOverPanel || s.nowOverCovers
            s.navMove = AppState.move(between: before.1, and: top.screen, whole: whole, fly: fly)
            if firstRunFades(from: before.1) { s.navMove = .fade }  // the iPhone first run's exit
        }
    }

    /// The covers of a half screen: which set shows, and the read for it.
    @inline(never) private mutating func halfCoversAfter(_ was: RunBefore) {
        let (before, wasSignedIn, rowBefore, wasOffline, artBefore) = (was.before, was.wasSignedIn, was.rowBefore, was.wasOffline, was.artBefore)
        // The covers of a half screen: on the main menu, new random ones when the menu opens.
        // On both, the selected row's covers a moment after the selection changes. On Playlists,
        // the covers that show stay until the selected playlist's tracks are read.
        // Picking them reads the whole library, so it runs only when something they use changed.
        if case .reset = action {} else if before.1 == .main && top.screen != .main { s.pickMenuArt(row: rowBefore) { [env] in env.random(1 << 30) } }
        if case .reset = action {} else if s.isHalf(top.screen) {
            let opened = before.1 != top.screen || before.0 != s.stack.count
            var menuSet = false  // the covers picked when the menu closed (`menuArt`)
            if opened && top.screen == .main {
                // Covers flow: from the first run, the main menu keeps the set whose covers it loaded:
                // its seed, and the set itself while its covers are still in the pool (CLA-315's
                // keep rule in `refreshArt`), also when a late reread changed the pool (Codex P2).
                menuSet = s.takeMenuArt()
                let kept = menuSet || (before.1 == .yourMusic && firstRunKeepsMenuSeed())
                if !kept { s.artSeed = env.random(1 << 30) }
                s.artRow = s.mainRow; s.artUntil = 0
                if !kept {
                    s.artSkip = []; s.artAvoid = nil  // CLA-303: a fresh set, as before
                    s.artPicked = nil  // CLA-315: and picked again
                }
            } else if s.halfRow != rowBefore || opened {
                s.artUntil = now + artDelay
            }
            if !menuSet && (opened || (s.artRow, s.current, s.loadedTracks) != (artBefore.0, artBefore.2, artBefore.3) || s.library != artBefore.1 || s.extraTracks != artBefore.4) {
                s.refreshArt()
            }
            // The list that the covers come from: the selected playlist or artist, or `albumsList` for the main
            // menu's rows (see `refreshArt`), which nothing else reads at first open.
            let artList: String? = switch s.artRow {
            case .playlist(let id)?, .artist(let id)?, .artistSongs(let id)?: id  // CLA-222: an artist reads as Playlists does; CLA-406: "All" too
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
    }

    /// Card BA.2, change 238 (Jason OK 15:59 JST 11-12): the first-run hints as a queue. It
    /// starts when "You’re all set" goes on to the main menu after the first setup. One hint at
    /// a time: Play, then Next, then MENU. A press of its button ends a hint, also before it
    /// shows. Other input only hides it; it shows again after `tourRest` with no input, on its
    /// screen. A hint hidden `tourHideMax` times while its words showed is done. When all
    /// three are done, the tour and the BA hints end for good (CTO rule from BA.1).
    @inline(never) private mutating func tourAfter(_ was: RunBefore) {
        let (before, tourShown) = (was.before, was.tourShown)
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
            .searchType, .searchDelete, .wheelFollow:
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

    /// Card BA: one first-time hint at a time, after setup, with no toast. A hint stops while its
    /// screen does not show, and starts again later. Change 139: the MENU hint shows on a list
    /// opened from the main menu, with no load or message; going deeper, it starts again on the
    /// new list. Changes 176 and 177: the play/pause hint, then on a later visit the next hint,
    /// show on Now Playing once a song has played 10 s.
    @inline(never) private mutating func hintsAfter(_ was: RunBefore) {
        let (before, playHintDone) = (was.before, was.playHintDone)
        if !playHintDone && s.hintsDone.contains(.playPause) { s.hintPlaySeq = s.navSeq }
        func playing() -> Bool {
            top.screen == .now && s.current != nil && s.isPlaying && s.nowMode == .volume && s.overlayUntil <= now
        }
        func fits(_ hint: Hint) -> Bool {
            guard s.setupDone, s.signedIn, s.stack.first?.screen == .main, !s.hintsDone.contains(hint), !s.innerShows else { return false }  // #1170
            switch hint {
            // Not over the beta warning (card BI v2): its own rows say what to do.
            case .menu: return s.stack.count > 1 && top.screen.isList && !top.loading && !top.error
                && top.screen != .betaSoon && top.screen != .betaNew
            // On Now Playing, only while a song plays and that row shows the time bar: the tip
            // takes its place, and the volume bar, a scrub or a setting needs that row.
            case .playPause: return playing()
            case .next: return playing() && s.hintsDone.contains(.playPause) && s.navSeq != s.hintPlaySeq
            case .tourPlay, .tourNext, .tourMenu, .tourMenuBar, .tourTurn: return false  // see `tourAfter`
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
    case .wheel, .select, .play, .next, .prev, .holdCenter, .toggleShuffle, .cycleRepeat, .wheelFollow, .wheelFollowEnd: return true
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
@inline(never) private func flowFirst(_ s: inout AppState, _ action: Action, _ now: Double) -> Action {
    // CLA-370: any other input ends the thumb's follow (Select, Play and MENU act on its middle
    // cover). A finger on the strip starts where the follow draws it, so the strip does not jump.
    if s.wheelFollow != nil && action.isUserInput && !action.isWheelFollow {
        if case .flowDrag = action, s.flowGesture == nil, let shown = s.wheelShownPos(at: now) {
            s.flowGesture = .drag(start: shown, travel: 0)
            s.flowCaught = false
        }
        s.wheelFollow = nil
    }
    if case .flowTap(let index) = action, s.flowTakes, index == s.top.sel, !s.flowCaught {
        s.flowGesture = nil
        return .select
    }
    if s.flowGesture != nil && action.isUserInput && !action.isFlow { s.flowGesture = nil }
    return action
}

/// #1170: a wheel or button action that the inner album screen does not have, while it shows:
/// it does nothing. `.select` is Try Again on Can't Reach, the screen's or the open page's.
/// Out of `reduce`'s frame, which is near the macOS test stack limit (#1179, CLA-187).
@inline(never) func innerDrops(_ s: AppState, _ action: Action) -> Bool {
    guard s.innerShows, action.innerDrops else { return false }
    return !(action == .select && s.innerRetries)
}
