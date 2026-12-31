import Foundation

/// CLA-350: the service, setup and log out helpers and `applySession`,
/// moved out of Reducer.swift with no change.
extension ReducerRun {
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
        s.inner = InnerAlbums()  // #1170: the inner display's album, open page and read were that account's
        // CLA-365 (Codex on #1000): the downloaded set was that account's; the setting and the network stay.
        s.offlineBox.value.downloaded = nil; s.offlineBox.value.loading = nil; s.offlineBox.value.cut = nil
        s.offlineBox.value.session &+= 1  // Codex on #1004: a read still running is that account's
        s.toast = ""; s.toastUntil = 0  // an older toast must not cover the login words
        s.hint = nil; s.hintAt = 0; s.hintTip = false; s.heldToast = ""  // nor a toast that waited for a hint
        s.tourRestAt = now  // the tour queue stays for the next login (card BA.2)
        s.pendingService = nil
        s.startToken = nil; s.startOnCovers = false  // a late read must not fill the next account's library
        s.rememberedArt = []  // CLA-202: the last account's covers do not show for the next one
        s.rememberedCoverIDs = RememberedCoverIDs()  // CLA-367: nor its cover IDs (the app removes the file)
        s.coverReadsBox.value = CoverReads()  // #1425: nor covers still on their way
        s.firstRunBox.value = FirstRunFlow()  // the first run's flow was that account's: no exit after it (Codex on set #1011)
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
    @inline(never) mutating func applySession() {
        switch action {
        case .launch:
            if s.signOutPending { sendSignOut() }  // paid flow: the call failed before
            guard !s.signedIn, s.stack == [Frame(screen: .login)] else { return }
            if !s.setupDone { s.stack = [Frame(screen: .hello)]; s.helloAt = now; firstRunOpens() }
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

        case .restored(let token, let ok): sessionRestored(token, ok: ok)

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
            if top.screen == .hello { s.helloAt = now; firstRunOpens() }  // Hello starts as the device lands

        case .reset: resetDevice()
        default: break
        }
    }

    /// `.restored`: the check of the stored login ended.
    /// Out of `applySession`, with its own debug stack frame.
    @inline(never) private mutating func sessionRestored(_ token: Int, ok: Bool) {
        guard s.restoring, s.authAttempt == token else { return }  // from before a reset
        s.restoring = false
        // CLA-120: the main menu showed while the stored login was checked. With none, the
        // login screen shows, as before.
        let onMain = !s.signedIn && s.setupDone && s.stack.first?.screen == .main
        guard ok else {
            if onMain && s.platform == .phone && s.service == .appleMusic {
                // #1289 (Jason's OK 16:27 JST 12-24): on the phone this is an iPhone never
                // asked for access (refused access is `.accessDenied`). The built first run
                // plays again: Hello, whose press asks, then "Music" to the main menu. Only
                // `setupDone` changes (saved, true again at the end of Music).
                s.setupDone = false
                s.stack = [Frame(screen: .hello)]; s.helloAt = now; firstRunOpens()
            } else if onMain {
                s.stack = [Frame(screen: .login)]
            }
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
        if top.screen == .albums || top.screen == .coverFlow || top.screen == .artists
            || top.screen.artistOfAlbums != nil { readAllForAlbums() }  // CLA-406
        // During setup, Hello and the color pick stay. The login screen goes on, and so does
        // Access is off after access was turned on (card BM, 258).
        if top.screen == .login || top.screen == .accessOff { setupNext() }
        if top.screen == .premium {
            // "Check again" found Premium: the green check for a beat, then on (screen 135).
            s.premiumFound = true; s.premiumAt = now
            s.beatUntil = now + AppState.beatTime
        }
    }

    /// `.reset`: a new state that keeps the counters, the settings, the Mac and the build.
    /// Out of `applySession`, with its own debug stack frame.
    @inline(never) private mutating func resetDevice() {
        stop()
        let (tok, gen, auth, art) = (s.tok, s.playGen, s.authAttempt, s.artTok)  // keep counters so callbacks from before the reset stay stale
        let nav = (s.navSeq, s.wholeSeq, s.wholeCame)  // keep the screen's identity, so the skin does not slide the reset screen in
        let settings = s.settings  // saved settings stay
        let (battery, spotifyApp, beta) = (s.battery, s.spotifyApp, s.beta)  // the Mac and the build, which a reset does not change
        let words = s.words  // the active service's library, which a reset does not change
        let use = s.launchUse  // CLA-203: this launch's counts go on (Codex on #531)
        let writer = s.hasLibraryWriter  // #809: the app's library writer stays
        let shape = s.phoneScreen  // the window's shape, which a reset does not change
        let look = (s.systemDark, s.artistAlbumsOff, s.letterListsOff, s.bodyBuildOff, s.listFirstOff, s.bodyBuild, s.custom)  // the iPhone's look too
        let hold = (s.hold, s.lockedTouches)  // CLA-455: the switch stays where the person put it
        s = AppState(platform: s.platform)  // CLA-202: the device stays
        (s.hold, s.lockedTouches) = hold
        s.launchUse = use; s.hasLibraryWriter = writer; s.phoneScreen = shape; (s.systemDark, s.artistAlbumsOff, s.letterListsOff, s.bodyBuildOff, s.listFirstOff, s.bodyBuild, s.custom) = look  // before the settings below
        s.tok = tok; s.playGen = gen; s.authAttempt = auth; s.artTok = art; (s.navSeq, s.wholeSeq, s.wholeCame) = nav; s.settings = settings
        s.battery = battery; s.spotifyApp = spotifyApp; s.beta = beta; s.words = words
    }
}
