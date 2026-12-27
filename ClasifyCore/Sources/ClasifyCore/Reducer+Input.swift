import Foundation

/// CLA-350: the wheel, cover tap, Cover Flow finger and select actions,
/// moved out of Reducer.swift with no change.
extension ReducerRun {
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
            if top.screen == .brightness {  // CLA-360: as the volume bar, 5 a step, 20 steps
                s.brightness = clamp(s.brightness + d * 5, 0, 100)
                return
            }
            if case .bodyColor(let part) = top.screen {  // CLA-408: the active bar; the device follows at once
                s.custom.turn(part, s.bodyColorBar, by: d)
                return
            }
            if top.screen == .color || top.screen == .pickBody {
                if s.colorTurnAt == 0 { s.colorTurnAt = now }  // card AW: the first turn
            }
            if top.screen == .about {
                // Change 210: a turn wakes a sleeping capybara with a wave, and does not scroll.
                // #1312 (Jason, card 18:08 JST 12-24, "The list moves"): on the iPhone, where Cappy
                // sits at the end of About, the turn moves the list at once, as on any screen; a
                // sleeping Cappy wakes with a wave when the list reaches the end, where it shows.
                let pose = s.aboutPose(at: now)
                let asleep = pose.pose == .sleep, phone = s.platform == .phone
                if asleep && !phone { s.aboutWaveAt = now; return }
                // Card BF, change 207: one step a turn, however fast. A step that moves shows
                // the scroll bar for 1.5 s.
                let off = clamp(top.off + d.signum(), 0, s.aboutLastStep)
                if off != top.off { top.off = off; s.scrollUntil = now + scrollBarTime }
                if asleep {  // the iPhone: Cappy sleeps on until the end shows
                    if off == s.aboutLastStep { s.aboutWaveAt = now }
                    return
                }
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
            if top.screen == .bodies { s.bodyBuild = BodyBuild.allCases[sel] }  // CLA-408: the whole device changes at once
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
                frames[2].off = max(row - panelRows + 1, 0)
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
    /// CLA-370: the thumb's follow of the phone's Cover Flow strip (`WheelFollow`). A turn moves
    /// the place by a part of a cover; the middle cover follows it past each half; the turn's own
    /// 24-degree steps count for the big letter, and while it shows they are letter steps, as built.
    @inline(never) mutating func applyWheelFollow() {
        guard s.wheelFollows else { s.wheelFollow = nil; return }
        let albums = s.coverFlowAlbums
        let last = Double(albums.count - 1)
        if s.letterUntil > 0 && now > s.letterUntil { s.letterUntil = 0 }  // before its tick
        switch action {
        case .wheelFollow(let turned):
            // A new turn starts at the middle cover; one during the lift's glide keeps its speed.
            var f = s.wheelFollow.flatMap { $0.liftedAt == nil ? $0 : nil }
                ?? WheelFollow(at: top.sel, now: now, spring: s.wheelFollow?.spring)
            var left = turned - f.turned
            f.turned = turned
            if left != 0 {
                if let at = f.restStart(now: now) { f.log.rests += 1; f.log.longestRest = max(f.log.longestRest, now - at) }
                f.log.movedAt = now
                f.still = false
            }
            f.log.degrees += abs(left)
            while left != 0 {
                // The part of the turn up to the next 24-degree step, then that step.
                let toStep = left > 0 ? WheelFollow.degreesPerCover - f.detent : -WheelFollow.degreesPerCover - f.detent
                let part = abs(left) < abs(toStep) ? left : toStep
                left -= part
                // Exactly on the step when the part reaches it (no rounding left over).
                f.detent = part == toStep ? (toStep > 0 ? WheelFollow.degreesPerCover : -WheelFollow.degreesPerCover) : f.detent + part
                if s.letterUntil == 0 {
                    let to = min(max(f.place + part / WheelFollow.degreesPerCover, 0), last)
                    let atEnd = to != f.place + part / WheelFollow.degreesPerCover
                    if atEnd && !f.log.wasAtEnd { f.log.atEnd += 1 }
                    f.log.wasAtEnd = atEnd
                    f.place = to
                    let sel = WheelFollow.middle(to, from: top.sel)
                    if sel != top.sel {
                        f.log.covers += abs(sel - top.sel)
                        top.sel = sel
                        s.coverFlowAlbum = albums[sel].id
                    }
                }
                guard abs(f.detent) >= WheelFollow.degreesPerCover else { continue }
                let sign = f.detent > 0 ? 1 : -1
                f.detent -= Double(sign) * WheelFollow.degreesPerCover
                if s.letterUntil > 0 {
                    moveCoverFlow(sign, wheel: true)  // a letter step, as built
                } else if countWheelStep(sign) {
                    // The full circle: the big letter starts on the middle cover, with no step of its own.
                    f.log.letters += 1
                }
                if s.letterUntil > 0 {
                    // While the letter shows, the follow waits on the middle cover; it goes on
                    // from there once the letter has gone. The strip glides there from where it
                    // is (CLA-308: the real neighbours, no letter strip), so it shows no jump.
                    f.place = Double(top.sel)
                    f.spring.retarget(f.place, now: now, response: WheelFollow.response)
                }
            }
            if s.letterUntil == 0 { f.spring.retarget(f.place, now: now, response: WheelFollow.response) }
            s.wheelFollow = f
        case .wheelFollowEnd:
            guard var f = s.wheelFollow, f.liftedAt == nil else { return }
            if s.letterUntil > 0 {
                // The letter goes on as built; the real strip under it still glides to the middle
                // cover (Codex on #993), and the follow ends when that glide rests.
                f.liftedAt = now
                f.still = false
                s.wheelFollow = f
                return
            }
            if let at = f.restStart(now: now) { f.log.rests += 1; f.log.longestRest = max(f.log.longestRest, now - at) }
            f.log.liftGap = abs(f.place - f.place.rounded())
            // The built glide to the middle cover, from the strip's place and speed.
            f.place = Double(top.sel)
            f.spring.retarget(f.place, now: now, response: CoverFlowSpring.response)
            f.liftedAt = now
            f.still = false
            s.wheelFollow = f
        default: break
        }
    }
    /// CLA-370, on `.tick`: the lift's glide came to rest (the follow ends), or the strip rests
    /// under a still thumb (the skin stops drawing frames until the next turn).
    mutating func restWheelFollow() {
        guard let f = s.wheelFollow else { return }
        guard s.wheelFollows else { s.wheelFollow = nil; return }
        guard f.spring.rests(at: now) else { return }
        if f.liftedAt != nil { s.wheelFollow = nil } else if !f.still { s.wheelFollow?.still = true }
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
                } else if (s.features.licenses && top.off >= AppState.aboutLicensesStep)
                            || (top.off == AppState.aboutStatusStep && s.aboutStatus.opens) {
                    // Change 213: the Licenses list; card BF.2 (change 361): Activation. The pose
                    // waits as it is until About shows again. A press while it waves leaves it
                    // standing, as the wave's end would.
                    s.aboutIdleHold = pose.pose == .wave ? AboutPoseNow(pose: .stand, since: now, from: .wave, cut: true) : pose
                    s.stack.append(Frame(screen: top.off == AppState.aboutStatusStep ? .activation : .licenses))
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
            if case .bodyColor = top.screen {  // CLA-408: the next bar, then Color again
                top.sel = (top.sel + 1) % BodyColorBar.allCases.count
                return
            }
            if firstRunCoversError() { return }  // the iPhone's first run still writes over the error screen
            if firstRunRetry() { return }  // #1264: the iPhone's retry after the first run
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
            if firstRunCenter() { return }  // the iPhone's first run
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
            case .artist(let id):
                // CLA-406: its albums, with "All" on top. Never loads: the albums are known.
                if opensAlbums(ofArtist: id) { return open(.artistAlbums(artist: id)) }
                open(.tracks(playlist: s.artistList(id)))  // CLA-259: or its popular songs
            case .artistSongs(let id): open(.tracks(playlist: id))  // CLA-406: all songs of the artist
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
            case .darkMode: s.darkMode = s.darkMode.next  // the skin draws the new look at once
            case .keepScreenOn: s.keepScreenOn.toggle()  // CLA-226: the phone shell sets the idle timer
            case .offlineMode: s.offlineSetting.toggle()  // CLA-365: no toast; open lists change at once
            case .brightness: s.stack.append(Frame(screen: .brightness))  // CLA-360: MENU comes back
            case .wheelColor: s.wheelColor = s.wheelColor.next  // the skin redraws the wheel at once
            case .bodies:  // CLA-408: it opens on the current build
                s.stack.append(Frame(screen: .bodies))
                top.sel = BodyBuild.allCases.firstIndex(of: s.bodyBuild) ?? 0
            case .build(let build):  // the turn already changed the device: back to Settings, or on to Custom
                if build == .custom { s.stack.append(Frame(screen: .customBody)) } else { s.stack.removeLast() }
            case .customShell: s.custom.shell = s.custom.shell.next
            case .customWheel: s.stack.append(Frame(screen: .bodyColor(.wheel)))
            case .customTextMode: s.custom.text = s.custom.text == nil ? s.custom.shownText : nil  // from Auto's color
            case .customText: s.stack.append(Frame(screen: .bodyColor(.text)))
            case .haptics: s.haptics = s.haptics.next  // the next tap uses it (PhoneHaptics)
            case .settingsGroup(let group): s.stack.append(Frame(screen: .settingsGroup(group)))  // CLA-373: MENU comes back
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
                s.aboutFounder = s.founderNow == true  // #1360: decided once, at open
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
}

extension ReducerRun {
    /// CLA-406: Center on artist `id` opens its albums: on Artists, with the Artists setting My
    /// Songs, when its albums are known and there are two or more. Else its songs, as before.
    private func opensAlbums(ofArtist id: String) -> Bool {
        guard s.features.artistAlbums, s.stack.last?.screen == .artists, !s.artistsOpenPopular else { return false }
        return (s.artistAlbums(id)?.count ?? 0) >= 2
    }
}
