import ClasifyAppleMusic
import ClasifyCore
import AVFAudio
import ClasifyShell
import ClasifySkins
import Foundation
import QuartzCore
import UIKit

/// Builds the iPhone app's one store: Apple Music through MusicKit, the same shared code as
/// the Mac. No Spotify, no On This Mac, no activation, no beta notices (`Features` for `.phone`).
/// No analytics: nothing sets `onBetaEvent`.
@MainActor @Observable
final class PhoneModel {
    let store: Store
    /// The album covers that the skin draws: MusicKit Artwork URLs, and for a library song with no
    /// server cover the picture stored with it (#1453, `PhoneOwnPictures`). The phone draws the main menu and Now Playing covers large (CLA-202), so the
    /// loader keeps their large covers. They also stay on disk in the Caches folder, at most
    /// 500 MB (#1355; 300 MB from CLA-307), so they show at launch before the network answers (Jason 17:34 JST 12-12).
    /// CLA-308: Cover Flow's small covers load 30 places ahead on each side, so a fast spin
    /// finds them in memory.
    let artwork = ArtworkLoader(
        libraryImage: PhoneModel.ownPicture, largeCovers: true, disk: PhoneModel.coverStore, preload: AppState.coverFlowPreloadNear, fetch: PhoneModel.walkCovers)
    /// The cover files on disk (CLA-202), also read for Cover Flow's small copies (CLA-308 part 1).
    private static let coverStore = DiskCoverStore.inCaches()
    /// CLA-308, CLA-364: the one display link: the Cover Flow glide measure and the 120 Hz request
    /// of the large moves.
    let frameRate = PhoneFrameRate(fastFrames: Features(.phone).fastFrames)
    /// Move-120 plan 3 (Jason "Yes quite smooth" 14:23 JST 12-19, build 138): the push, the pop
    /// and the doors take their place from the app's own 120 Hz clock (`frameRate.driver`).
    var moveDriver: MoveDriver? { Features(.phone).clockMoves ? frameRate.driver : nil }
    /// The Simulator walk's covers (`SimWalk`), nil in every other build and in hand mode
    /// (`SimHand`, real covers): the network as before.
    #if SIM_WALK || (DEBUG && targetEnvironment(simulator))
    nonisolated static let walkCovers: ArtworkLoader.CoverFetch? = SimWalk.on ? SimWalk.coverFetch : nil
    private static let ownPicture = SimWalk.on ? SimWalkOwn.picture : PhoneOwnPictures.picture
    #else
    nonisolated static let walkCovers: ArtworkLoader.CoverFetch? = nil
    private static let ownPicture = PhoneOwnPictures.picture
    #endif
    /// CLA-308 part 1: when the small copies are built (`CoverFlowTiny.Builds`), whether Cover
    /// Flow showed at the last tick (an opening is a visit), and whether the account was signed in.
    @ObservationIgnored private var tinyBuilds = CoverFlowTiny.Builds()
    @ObservationIgnored private var tinyOnCoverFlow = false
    @ObservationIgnored private var tinySignedIn = false
    /// The Cover Flow list's signature (`CoverFlowTiny.signature`), and the album lists it was
    /// read from (`AppState.albumListsGeneration`).
    @ObservationIgnored private var tinySignature = 0
    @ObservationIgnored private var tinyListsGeneration = -1
    /// Tiny on disk (Jason decided 2026-12-19 15:34 JST): the small copies' file in Caches, read
    /// once at launch (and at the visit after a memory warning) before any build, written by
    /// `TinyCoverWrites`' rules, removed at a sign-out.
    @ObservationIgnored private let tinyFile = TinyCoverFile.inCaches()
    @ObservationIgnored private var tinyWrites = TinyCoverWrites()
    @ObservationIgnored private var tinyFileNeedsRead = true
    @ObservationIgnored private var tinyFileReading = false
    @ObservationIgnored private var tinyFileAfterWarning = false
    @ObservationIgnored private var ticker: Task<Void, Never>?
    /// CLA-365 way A (log only): when the downloaded-only read and the no-network song line run.
    @ObservationIgnored private var downloadedGate = DownloadedLines.Gate()
    @ObservationIgnored private var downloadedSession = DownloadedLines.SessionRead()
    /// #1292 (log only): one line each time a Can't Reach look first shows.
    @ObservationIgnored private var cantReachLog = CantReachLog()
    /// #1292 (log only): the Simulator's walk or hand mode runs a fake library (set at the start).
    @ObservationIgnored private var fakeLibrary = false
    /// #1340 (log only): one line per song whose Now Playing cover takes no tap.
    @ObservationIgnored private var coverTapMissLog = CoverTapMissLog()
    /// CLA-365: the Cover Flow item count the launch read waits on (it may stay 0), and since when it holds.
    @ObservationIgnored private var downloadedCount: Int?
    @ObservationIgnored private var downloadedCountSince = ContinuousClock.now
    /// CLA-365 PR B: the player, for the offline queue (`AppleMusicPlayer.downloaded`).
    @ObservationIgnored private let player: AppleMusicPlayer
    /// CLA-365 (CTO Q1): how long offline had no downloaded set.
    @ObservationIgnored private var unknownClock = DownloadedLines.UnknownClock()
    /// Offline main menu: a downloaded read came, or the network came back, so the downloaded
    /// music's large covers go to disk at the next good moment (`offlineCovers`); one run at a time.
    @ObservationIgnored private let offlineCoversDue: OfflineCoversDue
    @ObservationIgnored private var offlineCoversRunning = false
    /// Build 185 (log only): the keep line only when it says something new.
    @ObservationIgnored private var offlineCoversLine = OfflineCovers.LineGate()
    /// #1355: the reads when the downloaded music's covers were last marked in the disk store.
    @ObservationIgnored private var offlineCoversProtected: OfflineCovers.ReadKey?
    /// CLA-226, CLA-316, CLA-461: a touch that began on the dark screen. Its inputs, taps and holds
    /// do nothing, also a press that SwiftUI sends after the lift (`WakeGate`). Not the hold switch's.
    @ObservationIgnored private var wakeGate = WakeGate()
    /// CLA-455: with hold on, a touch on a control does nothing and counts once (the padlock blinks).
    @ObservationIgnored private var holdGate = HoldGate()
    /// CLA-462: the light tap when the app has turned on its side, or back.
    @ObservationIgnored let turnTap = PhoneTurnTap.shared
    /// CLA-226: the phone's real brightness while the screen is dark.
    @ObservationIgnored private let backlight = PhoneBacklight()
    /// CLA-364: the scene is active (the app in front), for the 120 Hz request's hold.
    @ObservationIgnored private var sceneIsActive = false
    /// CLA-226: a finger is down. While it stays down the screen does not go dark (Codex on #856).
    @ObservationIgnored private var fingerDown = false
    /// CLA-308: the memory warning observer, which turns off Cover Flow's read-ahead.
    @ObservationIgnored private var memoryWatch: (any NSObjectProtocol)?
    @ObservationIgnored private var haptics: PhoneHaptics?
    @ObservationIgnored private var battery: PhoneBattery?
    /// CLA-226: play log lines for battery use per screen state.
    @ObservationIgnored private let batteryLog: PhoneBatteryLog
    @ObservationIgnored private let badgeLog = PhoneBadgeLog()  // CLA-318: log only
    @ObservationIgnored private let volume: PhoneVolume
    @ObservationIgnored private let lock = PhoneLockActivity()
    /// CLA-269: notices a change of the iPhone's Apple account while the app runs.
    @ObservationIgnored private let accountWatch: PhoneAccountWatch
    /// CLA-367 PR 3: the songs' cover IDs between launches (`coverIDs.json` in Caches).
    @ObservationIgnored private let coverIDs = PhoneCoverIDs()
    /// CLA-408: the metal shells' pictures, in memory only.
    @ObservationIgnored private var shellKeep = ShellKeep()

    init() {
        // CLA-230: the play log, in memory only. Its first line says which app and iOS this is.
        #if SIM_WALK || (DEBUG && targetEnvironment(simulator))
        // The walk reads stdout. #1267 (CTO, log only): hand mode echoes too, so the play log shows
        // in the Xcode console. Simulator Debug (or `SIM_WALK`) builds only, never TestFlight.
        if SimWalk.on || SimWalk.hand { PlayLog.shared.start(echo: SimWalk.echo) } else { PlayLog.shared.start() }
        #else
        PlayLog.shared.start()
        #endif
        PlayLog.shared.add("start build \(Self.build) iOS \(UIDevice.current.systemVersion)")
        // Jason 14:40 JST 12-12: the Now Playing wheel sets the phone's volume, as on the Mac.
        // CLA-321: the network for the player's prepare line. CLA-367: first of all, so its first
        // path (it comes on its own queue) is in before the first library read asks the catalog.
        NetworkPathLog.shared.start()
        let volume = PhoneVolume()
        let player = AppleMusicPlayer(volume: volume)
        let library = AppleMusicLibrary(covers: NoLibraryCovers(), own: PhoneOwnCovers())
        // CLA-303: the main menu's covers move only with Reduce Motion off and the app in front.
        var env = Dependencies.live
        env.artMoves = {
            MainActor.assumeIsolated {  // the Store runs the reducer on the main actor
                !UIAccessibility.isReduceMotionEnabled && UIApplication.shared.applicationState == .active
            }
        }
        #if SIM_WALK || (DEBUG && targetEnvironment(simulator))
        // The Simulator walk: a fake library and a silent player (no Apple Music account there).
        // Hand mode (`-FakeMusic`): its own fake library and a silent player that moves in real time.
        let walkPlayer = SimWalk.on ? SimWalkPlayer() : nil
        let handPlayer = SimWalk.hand ? SimHandPlayer() : nil
        let storePlayer: any Player = if let walkPlayer { walkPlayer } else if let handPlayer { handPlayer } else { player }
        let storeLibrary: any Library = if SimWalk.on { SimWalkLibrary() } else if SimWalk.hand { SimHandLibrary() } else { library }
        // #1292: hand mode's downloaded songs are its own fixed set, never the Simulator's real
        // (empty) library. The walk keeps the real read, as before.
        if SimWalk.hand { DownloadedRead.shared.stand = { SimHandLibrary.downloaded } }
        #else
        let (storePlayer, storeLibrary): (any Player, any Library) = (player, library)
        #endif
        let store = Store(player: storePlayer, library: storeLibrary, env: env, settings: UserDefaults.standard, platform: .phone)
        player.send = { [weak store] action in store?.send(action) }
        #if SIM_WALK || (DEBUG && targetEnvironment(simulator))
        walkPlayer?.send = { [weak store] action in store?.send(action) }
        handPlayer?.send = { [weak store] action in store?.send(action) }
        #endif
        // CLA-202: one reread after a catalog cover read that still failed, so covers fill.
        library.onRereadForCovers = { [weak store] in
            PlayLog.shared.add("cover reread: every list stale")  // repeat work (log only): not a library change
            store?.send(.libraryStale)
        }
        // Build 131: after a start with no network, a playlist's song cover from the remembered IDs.
        library.rememberedCover = { [weak store] song in store?.state.rememberedCover(of: song) }
        // #1425: the first library read gives its names first, and its covers land after them.
        library.listFirst.isOn = store.state.features.listFirst
        library.listFirst.wanted = { [weak store] in store?.state.coversWantedFirst ?? [] }
        library.listFirst.land = { [weak store] in store?.land($0) }
        // CLA-367: the network came back after skipped catalog asks: the lists read again.
        NetworkPathLog.shared.onBack = { [weak library] in library?.networkBack() }
        player.setActive(true)  // the one service, so it is always the active one
        // "Get Apple Music" opens Apple's page; "Open Settings" opens this app's page in Settings.
        store.onGetPremium = { Self.open("https://www.apple.com/apple-music/") }
        store.onOpenPrivacy = { Self.open(UIApplication.openSettingsURLString) }
        // CLA-230: About's Report a Problem shares the play log (memory only) as plain text
        // through the iOS share sheet, so a play fault on this iPhone can reach us.
        store.onOpenMail = { Self.shareLog() }
        // Covers flow: the first run's main menu covers load before "You’re all set".
        store.onPrefetchCovers = { [artwork] ids in await artwork.prefetch(ids) }
        // #809: a hold of the center on Now Playing adds the playing song to the library.
        store.libraryWriter = AppleMusicLibraryWriter()
        self.store = store
        self.player = player  // CLA-365 PR B
        artwork.glide = frameRate.probe  // CLA-308 (log only)
        // Smooth moves C2: while the display link runs, cover arrivals redraw once per frame.
        artwork.framed = { [weak frameRate] in frameRate?.linkRuns ?? false }
        frameRate.onFrame = { [weak artwork] in artwork?.flushArrivals() }
        let batteryLog = PhoneBatteryLog(store: store)
        self.batteryLog = batteryLog
        accountWatch = PhoneAccountWatch(store: store, library: library)
        // CLA-365 PR B: each downloaded-only read's set goes to the store (nil: a read that failed).
        // Codex on #1004: a read that an account change outlived is dropped (its session ended).
        let coversDue = OfflineCoversDue()  // `self` is not ready here: the closure keeps the flag only
        offlineCoversDue = coversDue
        DownloadedRead.shared.onSet = { [weak store] set, session in
            guard let store, session == store.state.offlineSession else { return }
            store.send(.downloadedRead(set))
            if set != nil { coversDue.on = true }  // the large covers of the downloaded music
        }
        // Codex on #1004: the player takes the set at the moment it reads a list, so a song picked
        // between two beats still gets the offline queue.
        player.downloadedNow = { [weak store] in
            guard let state = store?.state, state.downloadedOnly else { return nil }
            return state.downloaded
        }
        // CLA-438: the last song is prepared at the open, on every second start (a test, by the
        // start's second), and never over another app's sound.
        let openPrepareOn = OpenPrepare.on(atSecond: Calendar.current.component(.second, from: .now))
        PlayLog.shared.add("open prepare: test switch " + (openPrepareOn ? "on" : "off"))
        player.openPrepareBlock = {
            if !openPrepareOn { return .switchOff }
            if UIApplication.shared.applicationState == .background { return .notInFront }
            return AVAudioSession.sharedInstance().isOtherAudioPlaying ? .otherSound : nil
        }
        self.volume = volume
        PlayLog.shared.add(store.state.settings.playValues)
        // CLA-202: the last main menu covers, drawn from the disk cache before the library read.
        let covers = PhoneCovers()
        store.send(.coversRemembered(covers.remembered))
        coverIDs.load(into: store)  // CLA-367 PR 3: comes in a moment later, off the main actor
        // The saved lists are gone (Jason 16:18 JST 12-26): a `lists.json` left by builds
        // 142-143 is removed, unread, off the main actor.
        if let leftOver = LeftOverLists.inCaches() {
            Task { if let line = await leftOver.remove() { PlayLog.shared.add(line) } }
        }
        store.send(.launch)  // restores the stored login
        artwork.appStarted(in: store.state)  // CLA-416: the last run's cover is there from the first frame
        PhoneFounder.ask(store)  // #1360: the founder line on About, in memory only
        // The reducer's timers run on .tick, which this loop sends when `AppState.tickDue(at:)` says so.
        // CLA-224: the lock screen card's back, play/pause and next send the wheel's keys.
        LockKeys.press = { [weak store, lock] key in
            // CLA-269: a lock card press writes its own line (build 54 had 3 "send next" with no touch).
            PlayLog.shared.add("lock card: " + (key == .prev ? "prev" : key == .next ? "next" : "play/pause"))
            lock.pressed()  // CLA-312 log
            switch key {
            // The song that plays, whatever screen is open (Codex on #731).
            case .prev: store?.send(.transport(.prev))
            case .playPause: store?.send(.transport(.playPause))
            case .next: store?.send(.transport(.next))
            }
        }
        // CLA-308: on a memory warning the read-ahead covers leave memory; the drawn ones stay.
        memoryWatch = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main
        ) { [weak self, artwork] _ in
            MainActor.assumeIsolated {
                artwork.memoryWarning()
                self?.tinyCopiesDropped()  // CLA-308 part 1: back at most once, at the next visit
                if let keep = self?.shellKeep { ShellImages.shared.run(keep.memoryWarning()) }  // CLA-408
                PhoneMemory.log(MemoryLine.memoryWarning, artwork: artwork)  // play log: memory line
            }
        }
        // Play log: a memory line after Cover Flow's close lines.
        artwork.onCoverFlowClosed = { [weak artwork] in
            if let artwork { PhoneMemory.log(MemoryLine.coverFlowClose, artwork: artwork) }
        }
        MainWork.shared.clock = { CACurrentMediaTime() }  // first-run freezes: the frames' clock
        MainWork.shared.onChange = { PhoneRunLoopWork.shared.set(on: $0) }  // smooth moves PR 1: "draw", "main tasks"
        ticker = Task { [weak self, weak store, artwork, covers, coverIDs, lock, backlight, batteryLog, badgeLog, frameRate] in
            let beat = Beat()  // tech debt step 2: the beat's rules and order are in the core
            // One step; `state` is the copy read at the top of the beat.
            @MainActor func runStep(_ step: BeatStep, _ state: AppState) {
                switch step {
                case .send(let action): store?.send(action)
                case .prefetchCovers: artwork.prefetchNext(in: state)
                case .rememberCovers:
                    covers.update(from: state)
                    coverIDs.update(from: state)  // CLA-367 PR 3
                case .updateLockCard: lock.update(from: state, artwork: artwork)
                case .badgeLog: badgeLog.tick(state)  // CLA-318
                case .backlight(let dark):
                    backlight.follow(dark: dark)  // CLA-226
                    frameRate.hold(dark || !(self?.sceneIsActive ?? false))  // CLA-364: none while dark
                case .keepAwake(let awake): Self.keepAwake(awake)  // CLA-226, CLA-317
                case .batteryLog: batteryLog.tick()  // CLA-226: a line every 5 minutes
                case .spotifyWarm, .lookForSpotifyApp, .raiseWindow: break  // the Mac's
                }
            }
            // Smooth moves PR 1 (log only): one span per beat step, by its case name.
            @MainActor func run(_ step: BeatStep, _ state: AppState) {
                MainWork.shared.measure("beat:" + MainWork.caseName(step)) { runStep(step, state) }
            }
            while !Task.isCancelled {
                try? await Task.sleep(for: Beat.every)
                guard let state = store?.state else { return }
                // First-run freezes (log only): the beat's own work is one span while the first run moves.
                MainWork.shared.measure("beat") {
                // From the copy read above: covers, lock card, a held finger, `.tick`, the badge line.
                for step in beat.phone(state, now: Dependencies.live.now(), fingerDown: self?.fingerDown == true) {
                    run(step, state)
                }
                // From the state after the sends, with `now` read again. CLA-226: the brightness
                // follows the dark state. CLA-317: auto-lock follows `keepAwake` alone, so after 2
                // minutes stopped the phone may lock from dark; the lock makes the app inactive,
                // and `PhoneBacklight.leave` sets the level back. A store gone after the sends
                // gives what today's loop gave: light, and the copy read above.
                let after = store?.state
                for step in beat.phoneAfterSends(after ?? state, now: Dependencies.live.now()) {
                    if case .backlight = step, after == nil { backlight.follow(dark: false); continue }
                    run(step, state)
                }
                // First run 120: the first run asks for 120 Hz until its time (never open).
                let fastUntil = (store?.state ?? state).firstRunFastUntil(at: Dependencies.live.now())
                frameRate.firstRun(until: fastUntil, now: Dependencies.live.now())
                let work = MainWork.shared  // smooth moves PR 1 (log only): one span per step
                work.measure("beat:tinyCovers") { self?.buildTinyCovers(state) }  // CLA-308 part 1
                work.measure("beat:tinyFiles") { self?.fetchTinyFiles(state) }  // tiny on disk: a first run's Cover Flow covers
                work.measure("beat:downloadedProbe") { self?.downloadedProbe(state) }  // CLA-365 way A (log only)
                work.measure("beat:coverTapMiss") { self?.coverTapMiss(store?.state ?? state) }  // #1340 (log only)
                work.measure("beat:cantReach") { self?.cantReach(store?.state ?? state) }  // #1292 (log only)
                work.measure("beat:offlineMode") { self?.offlineMode(store?.state ?? state) }  // CLA-365 PR B
                work.measure("beat:shells") { self?.keepShells(store?.state ?? state) }  // CLA-408
                work.measure("beat:offlineCovers") { self?.offlineCovers(store?.state ?? state) }  // offline main menu (Jason 16:40 JST 12-18)
                MainWork.shared.set(on: fastUntil != nil)  // first-run freezes: on while the first run moves
                frameRate.timeWork(at: CACurrentMediaTime())  // smooth moves PR 1: off `MainWork.linger` after the last move
                }
            }
        }
    }

    /// CLA-365 way A (log only). The launch read: once the library is read and the Cover Flow
    /// item count (0 too) held for 15 s, so after the tiny cover measure (with no network at
    /// once: build 131, `Gate.launchDue`); never while a song
    /// starts. The song line: each new song on screen while the path is unsatisfied, with where
    /// its Now Playing cover is.
    /// #1292 (log only): a line each time a Can't Reach look first shows. The library is fake in
    /// the Simulator's walk and hand mode.
    private func cantReach(_ state: AppState) {
        for line in cantReachLog.lines(for: state, now: Dependencies.live.now(), fake: fakeLibrary) { PlayLog.shared.add(line) }
    }

    /// CLA-408: both metal shells are drawn, off the main thread, while the person can choose a
    /// body; then only the shown one stays. Nothing runs for the two black builds outside of it.
    private func keepShells(_ state: AppState) {
        guard state.features.bodyBuild else { return }
        ShellImages.shared.run(shellKeep.step(used: ShellImages.metal(in: state), choosing: state.choosesBody))
    }

    /// #1340 (log only): why Now Playing's cover takes no tap, once per song.
    private func coverTapMiss(_ state: AppState) {
        if let line = coverTapMissLog.line(for: state) { PlayLog.shared.add(line) }
    }

    private func downloadedProbe(_ state: AppState) {
        guard state.features.downloadedProbe else { return }
        let satisfied = NetworkPathLog.shared.satisfied
        if downloadedGate.song(state.current?.track, satisfied: satisfied), let ref = state.current {
            let track = state.track(ref)
            PlayLog.shared.add(DownloadedLines.song(downloaded: DownloadedRead.shared.downloaded(ref.track),
                                                    cover: artwork.coverPlace([track?.largeCoverID, track?.coverID])))
        }
        // CLA-397: the row Offline Mode going On reads the set at once when none is known.
        if downloadedGate.settingOn(state.offlineSetting, known: state.downloaded != nil), downloadedCount == -1 {
            readDownloadedAgain(.offlineSetting)
        }
        guard downloadedCount != -1, state.signedIn, state.playlistsLoaded else { return }  // -1: the launch read ran
        let count = state.coverFlowAlbums.count
        if count != downloadedCount {
            downloadedCount = count
            downloadedCountSince = .now
        }
        let heldSeconds = (ContinuousClock.now - downloadedCountSince).inSeconds
        guard DownloadedLines.Gate.launchDue(heldFor: heldSeconds, satisfied: satisfied, offline: state.offlineSetting),
              state.startAskedAt == nil, !state.loadPending, downloadedGate.launch() else { return }
        downloadedCount = -1
        DownloadedRead.shared.run(why: .launch, network: satisfied, session: state.offlineSession)
    }

    /// CLA-365 (CTO Q1): one line when offline with no downloaded set ends.
    private func offlineMode(_ state: AppState) {
        guard state.features.offlineMode else { return }
        if let ms = unknownClock.tick(offline: state.isOffline, known: state.downloaded != nil, now: Dependencies.live.now()) {
            PlayLog.shared.add(DownloadedLines.unknown(ms: ms))
        }
        // Codex on #1004: a new account reads its downloaded set again, once its library is read.
        if downloadedSession.step(session: state.offlineSession, launchRan: downloadedCount == -1,
                                  ready: state.signedIn && state.playlistsLoaded && !state.restoring) {
            DownloadedRead.shared.run(why: .account, network: NetworkPathLog.shared.satisfied, session: state.offlineSession)
        }
    }

    /// Offline main menu (Jason 16:40 JST 12-18, CTO plan way A): after each downloaded read,
    /// and when the network comes back, the large covers that the main menu asks for the
    /// downloaded music go to disk, so they show with no network. Only with a network that is not
    /// in Low Data Mode (the files are ~100 KB; cellular is fine), not while Cover Flow shows,
    /// a song starts or the small copies build. One run at a time; a line per run. Also the
    /// "main art: empty" line when the main menu shows the notes mark.
    private func offlineCovers(_ state: AppState) {
        guard state.features.offlineMode else { return }
        if let line = artwork.mainArtEmptyLine(in: state, network: NetworkPathLog.shared.satisfied) { PlayLog.shared.add(line) }
        // Codex on set 130: a read that lands after the last run started brings new covers.
        let reads = state.offlineCoversReadKey
        if OfflineCovers.rearm(ranWith: offlineCoversDue.ranWith, now: reads) { offlineCoversDue.on = true }
        // #1355 (CTO point 1): the covers of the downloaded music go last in the store's trim
        // from the moment the downloaded read lands (or the reads change), before any fetch.
        if state.downloaded != nil, reads != offlineCoversProtected {
            offlineCoversProtected = reads
            let ids = state.downloadedArt.ids
            Task { [artwork] in await artwork.protectOnDisk(ids) }
        }
        guard offlineCoversDue.on, state.signedIn, state.downloaded != nil, Self.coversNetworkFit, state.top.screen != .coverFlow, state.startAskedAt == nil,
              !state.loadPending, !artwork.tinyBuilding, !offlineCoversRunning else { return }
        offlineCoversDue.on = false
        offlineCoversDue.ranWith = reads
        offlineCoversRunning = true
        let art = state.downloadedArt
        Task { [weak self, artwork] in
            // Codex on #1029: Low Data Mode or a lost network during the run stops it; the rest waits.
            let kept = await artwork.keepOnDisk(art.ids, go: { await MainActor.run { NetworkPathLog.shared.satisfied == true && NetworkPathLog.shared.constrained != true } })
            MainWork.shared.measure("task:offlineCovers") {  // CLA-385 (log only)
                if let kept {
                    if let line = self?.offlineCoversLine.line(albums: art.albums, playlists: art.playlists, covers: art.ids.count,
                                                               strip: art.strip, kept: kept) { PlayLog.shared.add(line) }
                    if kept.left > 0 { self?.offlineCoversDue.on = true }
                }
                self?.offlineCoversRunning = false
            }
        }
    }

    /// A network for the offline covers: satisfied and not in Low Data Mode.
    private static var coversNetworkFit: Bool {
        NetworkPathLog.shared.satisfied == true && NetworkPathLog.shared.constrained != true
    }

    /// CLA-365 PR B: a downloaded-only read again, after the launch read ran (a library change,
    /// the app back on the screen).
    private func readDownloadedAgain(_ why: DownloadedLines.Why) {
        guard store.state.features.offlineMode, downloadedCount == -1 else { return }
        DownloadedRead.shared.run(why: why, network: NetworkPathLog.shared.satisfied, session: store.state.offlineSession)
    }

    /// CLA-308 part 1: the small copies of the Cover Flow covers are made in the background when
    /// `CoverFlowTiny.Builds` says so: at once when the lists are whole (way A, 12-19; on a first
    /// run inside the wait before "You're all set"), else once the item count has held for 10 s,
    /// again for new items, and after a memory warning at most once, at the next visit.
    /// Sign-out drops them. Copies that came in during a glide are drawn after it.
    private func buildTinyCovers(_ state: AppState) {
        guard state.features.coverFlowTiny, let disk = Self.coverStore else { return }
        if tinySignedIn && !state.signedIn {
            artwork.dropTiny()
            tinyBuilds = CoverFlowTiny.Builds()
            removeTinyFile()
        }
        tinySignedIn = state.signedIn
        let onCoverFlow = state.top.screen == .coverFlow
        if onCoverFlow && !tinyOnCoverFlow { tinyVisit() }
        tinyOnCoverFlow = onCoverFlow
        artwork.flushTiny()
        readTinyFile(state)
        guard TinyCoverMeasure.ready(state), !tinyFileReading else { return }
        artwork.tinyOn = tinyBuilds.on
        writeTinyFile(state, leaving: false)
        // Codex on #983: the list's signature also changes when only its covers change. It walks
        // the songs (~24 ms for 1,150 albums and 9,200 songs, measured on Linux), so it is read
        // only when an input of the album lists changed: the store puts in new lists for each
        // change of the library, the Songs setting (Library Only / All), the artists, the service
        // words or the Cover Flow setting (`albumListsGeneration`).
        if state.albumListsGeneration != tinyListsGeneration {
            tinyListsGeneration = state.albumListsGeneration
            tinySignature = MainWork.shared.measure("beat:tinySignature") {  // smooth moves PR 1 (log only)
                CoverFlowTiny.signature(count: state.coverFlowAlbums.count, small: state.albumCovers, large: state.albumLargeCovers)
            }
        }
        guard tinyBuilds.tick(count: tinySignature, now: Dependencies.live.now(), building: artwork.tinyBuilding,
                              complete: CoverFlowTiny.listsComplete(state)) else { return }
        // The memory lines before and after show what the copies cost in the app's footprint;
        // neither is written when nothing is left to build.
        artwork.tinyBuilt = { [artwork] in PhoneMemory.log(MemoryLine.smallCopiesBuilt, artwork: artwork) }
        artwork.buildTiny(in: state, file: { id in CoverDisk.keeps(id) ? disk.fileURL(for: id) : nil }) { [artwork] in
            PhoneMemory.log(MemoryLine.smallCopiesStart, artwork: artwork)
        }
    }

    /// Tiny on disk (Jason 15:34 JST 12-19: "the rest download and build in the background after
    /// the menu"): after a first run's exit to the menu, Cover Flow's cover files that are not on
    /// disk come from the network (`CoverFlowTiny.fetchIDs`: the nearest first, 2 at a time,
    /// into the disk store and its 500 MB limit, nothing to memory), and the small copies are
    /// built from them. Once per launch. Not in Low Data Mode or with no network; it waits while
    /// Cover Flow glides or a screen move runs (CTO 12-19). One play-log line.
    private func fetchTinyFiles(_ state: AppState) {
        guard !tinyFetchDone, state.features.coverFlowTiny, state.firstRun.startAt != nil, state.firstRun.exited,
              state.signedIn, CoverFlowTiny.listsComplete(state), Self.coversNetworkFit, !offlineCoversRunning else { return }
        tinyFetchDone = true
        let ids = CoverFlowTiny.fetchIDs(in: state)
        let started = Dependencies.live.now()
        let frameRate = frameRate
        Task { [weak self, artwork] in
            // Before each pair: while the strip glides or the screen moves, the fetch waits.
            let kept = await artwork.keepOnDisk(ids, go: { await Self.waitStill(frameRate) })
            guard let self else { return }
            guard let kept else {
                self.tinyFetchDone = false  // another keep run was going: again at a later beat
                return
            }
            MainWork.shared.measure("task:tinyFetch") {  // CLA-385 (log only)
                PlayLog.shared.add(CoverFlowTiny.fetchLine(asked: ids.count, kept: kept, seconds: Dependencies.live.now() - started))
                if kept.fetched > 0 { self.tinyBuilds.filesCame() }  // the next beat builds their copies
            }
        }
    }
    @ObservationIgnored private var tinyFetchDone = false

    /// Waits until no glide and no screen move runs (checked every 100 ms), then says whether the
    /// network is fit.
    private static func waitStill(_ frameRate: PhoneFrameRate) async -> Bool {
        while frameRate.probe.moving(at: CACurrentMediaTime()) || frameRate.driver.running {
            try? await Task.sleep(for: .milliseconds(100))
        }
        return coversNetworkFit
    }

    /// CLA-308 part 1: a memory warning dropped the small copies (`ArtworkLoader.memoryWarning`).
    /// No rebuild by timer: at most once, at the next Cover Flow visit or app activation; a second
    /// warning turns them off until the next launch.
    private func tinyCopiesDropped() {
        if let line = tinyBuilds.memoryWarning() { PlayLog.shared.add(line) }
        tinyFileAfterWarning = !tinyBuilds.off  // the next visit reads the file first
    }

    /// CLA-308 part 1: Cover Flow opened, or the app came back. After a memory warning the
    /// file is read again first (tiny on disk), then the build makes what is missing.
    private func tinyVisit() {
        tinyBuilds.visit()
        if tinyFileAfterWarning {
            tinyFileAfterWarning = false
            tinyFileNeedsRead = true
        }
    }

    /// Tiny on disk: reads the file once (signed in), off the main actor. The build waits for it,
    /// so it makes only the copies the file did not have.
    private func readTinyFile(_ state: AppState) {
        guard tinyFileNeedsRead, state.signedIn, let file = tinyFile else { return }
        tinyFileNeedsRead = false
        tinyFileReading = true
        Task { [weak self, artwork] in
            let line = await artwork.readTiny(from: file)
            PlayLog.shared.add(line)
            self?.tinyFileReading = false
        }
    }

    /// Tiny on disk: writes the copies when `TinyCoverWrites` says so: they changed and held still 30 s, no build
    /// runs, nothing moves on screen (no glide, no screen move: CTO 12-19) and a minute passed,
    /// or the app leaves the front. Never an empty file, never before the file was read.
    private func writeTinyFile(_ state: AppState, leaving: Bool) {
        guard let file = tinyFile, state.signedIn, !tinyFileNeedsRead, !tinyFileReading, artwork.tinyBytes > 0,
              TinyCoverMeasure.ready(state) else { return }
        let now = CACurrentMediaTime()
        let still = !frameRate.probe.moving(at: now) && !frameRate.driver.running
        guard tinyWrites.step(version: artwork.tinyVersion, now: now, building: artwork.tinyBuilding, still: still,
                              leaving: leaving) else { return }
        Task { [artwork] in
            if let line = await artwork.writeTiny(to: file, in: state) { PlayLog.shared.add(line) }
        }
    }

    /// Tiny on disk: a sign-out removes the file (the next account has other covers).
    private func removeTinyFile() {
        tinyWrites.removed()
        tinyFileNeedsRead = false
        tinyFileAfterWarning = false
        guard let file = tinyFile else { return }
        Task {
            let line = await file.remove()
            PlayLog.shared.add(line)
        }
    }

    /// CLA-226, CLA-455: hold keeps the phone awake. iOS does not lock the phone by itself while the idle timer is
    /// off, and only while this app is in front. One play-log line when it changes.
    private static func keepAwake(_ awake: Bool) {
        guard UIApplication.shared.isIdleTimerDisabled != awake else { return }
        UIApplication.shared.isIdleTimerDisabled = awake
        PlayLog.shared.add("keep screen on: " + (awake ? "auto-lock off" : "auto-lock on"))
    }

    /// Starts the haptic tick and the battery reading, once, when the first scene is active.
    /// UIKit's device and feedback objects want a running app, not the `App` initializer.
    func startDevice() {
        guard haptics == nil else { return }
        // The phone has no 3D device that turns in, so nothing else sends this. Without it a
        // first launch keeps Hello waiting at its start for ever: no word, no begin text.
        store.send(.arrived)
        // The wheel click mixes with the music and never interrupts it (Apple: "audio from other
        // apps mixes with your audio"). The default, soloAmbient, is nonmixable. A failure keeps
        // the default; the click is not worth a crash.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        // #1492: a wish only, before the session starts: shorter sound buffers, so a wheel click can
        // come 30 ms after its step (`EvenClicker` logs what iOS gives).
        try? AVAudioSession.sharedInstance().setPreferredIOBufferDuration(ClickTiming.bufferHint)
        // The wheel's volume: the hidden volume view goes in the window, and the session starts.
        let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first { $0.isKeyWindow } ?? UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first?.windows.first
        AudioSessionLog.start()  // CLA-325 (log only): interruptions and route changes, before the session starts
        if store.state.features.downloadedProbe || store.state.features.offlineMode {
            NetworkPathLog.shared.onPath = { [weak self] satisfied in
                guard let self else { return }
                self.store.send(.networkPath(satisfied: satisfied))  // CLA-365 PR B: the 3 s rule
                if satisfied { self.offlineCoversDue.on = true }  // a fetch that the lost network cut short
                // CLA-365 way A: a read when the network goes.
                guard self.downloadedGate.path(satisfied: satisfied) else { return }
                DownloadedRead.shared.run(why: .noNetwork, network: satisfied, session: self.store.state.offlineSession)
            }
            // CLA-367: the monitor starts in `init` now, so a first path that came already is given here too.
            if let first = NetworkPathLog.shared.satisfied { NetworkPathLog.shared.onPath?(first) }
        }
        volume.install(in: window)
        let haptics = PhoneHaptics(store: store)
        store.onWheelStep = { [weak haptics] in haptics?.step() }
        turnTap.tap = { [weak haptics] in haptics?.iconTap() }  // CLA-462
        store.onFlowTick = { [weak haptics] in haptics?.flowTick() }  // CLA-306: a click and a tap per cover
        store.onHoldChange = { [weak self] in self?.holdChanged() }  // CLA-455
        // CLA-306: a coast's steps come from the store, not through `send`: their covers load now too.
        store.onFlowMoved = { [weak store = self.store, artwork = self.artwork] in if let store { artwork.coverFlowMoved(in: store.state) } }
        // Plan 2 fix 1: the covers to hold change with the screen, in the same turn.
        store.onCoversShift = { [weak store = self.store, artwork = self.artwork] in if let store { artwork.coversShifted(in: store.state) } }
        self.haptics = haptics
        battery = PhoneBattery(store: store)
        batteryLog.start(artwork: artwork)  // after PhoneBattery turns the battery reading on
        accountWatch.onLibraryChange = { [weak self] in self?.readDownloadedAgain(.libraryChange) }  // CLA-365 PR B
        #if SIM_WALK || (DEBUG && targetEnvironment(simulator))
        // The walk's fake account must not meet the real (empty) one: no account watch.
        fakeLibrary = SimWalk.fake  // #1292 (log only)
        if SimWalk.on { SimWalkRun.start(store: store, finger: { [weak self] in self?.walkFinger($0) }); return }
        if SimWalk.hand { PlayLog.shared.add("hand mode: fake music"); return }
        #endif
        accountWatch.start()
    }

    /// CLA-226: the app's state changed: a battery line.
    func appPhase(_ name: String) {
        batteryLog.appState(name)
        haptics?.phase(name)  // log only (Jason 👍 11:27 JST 12-19)
    }

    /// CLA-269: back on the screen. The account may have changed while the app was away.
    func appActive() {
        tinyVisit()  // CLA-308 part 1: an activation is a visit
        guard haptics != nil else { return }  // the first start checks in `startDevice`
        #if SIM_WALK || (DEBUG && targetEnvironment(simulator))
        if SimWalk.fake { return }
        #endif
        accountWatch.notice("app active")
        readDownloadedAgain(.active)  // CLA-365 PR B: downloads may have changed while away
    }

    /// CLA-249: the wheel's press taps: firm at the touch, lighter at the lift. CLA-226: none
    /// in the dark. CLA-461: with hold on a press on the lit screen feels the same, and counts. The
    /// wheel gives no lift there after a turn.
    var wheelFeel: WheelFeel {
        WheelFeel(down: { [weak self] in
                      guard let self, !self.quiet else { return }
                      self.haptics?.wheelDown()
                      if self.store.state.hold { self.locked(self.holdGate.locked()) }
                  },
                  lift: { [weak self] in
                      guard let self, !self.quiet else { return }
                      self.haptics?.wheelLift()
                  })
    }

    /// CLA-455: the first locked input of a touch counts; the rest of that touch does nothing.
    private func locked(_ verdict: HoldGate.Verdict) {
        if verdict == .count { store.send(.lockedTouch) }
    }

    /// CLA-455: the hold switch reached On or Off (`Store.onHoldChange`): one wheel click by the
    /// Clicker setting, and one press tap by the Haptics setting.
    private func holdChanged() {
        if store.state.clicker { Clicker.shared.click() }
        haptics?.press()
        PlayLog.shared.add("hold: " + (store.state.hold ? "on" : "off"))
    }

    /// CLA-226: the screen is dark, or the touch that began in the dark is still down.
    private var quiet: Bool { wakeGate.holds(at: Dependencies.live.now()) || store.state.backlightDark }

    /// CLA-226: a finger came down anywhere (`PhoneWakeTouch`). On the lit screen it starts the
    /// 20 s to dark again, also where no control is (Codex on #856). CLA-461: on the dark screen it
    /// does nothing; the hold switch lights the screen itself (`.wake`), before or after this call.
    func touchBegan() {
        fingerDown = true
        holdGate.touchBegan()
        wakeGate.touchBegan(dark: store.state.backlightDark)
        if store.state.hold && !store.state.backlightDark { store.send(.touchDown) }
    }

    /// CLA-226: the dark screen lights, and the brightness comes back at once, not on the next tick.
    private func wake() {
        store.send(.wake)
        backlight.follow(dark: store.state.backlightDark)
    }

    /// CLA-226: the last finger lifted. CLA-316: a dark touch's gate stays shut until the next
    /// touch (or 1 s), so a press that SwiftUI sends after this lift is dropped too.
    func touchesEnded() {
        fingerDown = false
        if store.state.hold && !store.state.backlightDark { store.send(.touchDown) }  // the 20 s count from the lift
        wakeGate.lifted(at: Dependencies.live.now())
    }

    /// CLA-226: the app left the front or came back. The dark screen lights at once.
    func sceneActive(_ active: Bool) {
        AppActiveLog.shared.phase(active: active)  // CLA-321 (log only)
        if !active { wakeGate.left() }
        sceneIsActive = active
        turnTap.gate.front(active, at: Dependencies.live.now())  // CLA-462
        frameRate.hold(!active || store.state.backlightDark)  // CLA-364: no 120 Hz request off the front
        // The person's level comes back before anything else when the app leaves the front.
        if active { backlight.enter() } else { backlight.leave() }
        store.send(active ? .appActive : .appInactive)
        if !active { coverIDs.update(from: store.state, leaving: true) }  // CLA-367 PR 3: a changed table goes to disk now
        if !active { writeTinyFile(store.state, leaving: true) }  // tiny on disk: changed copies go to disk now
    }

    /// An input from the skin. A press of the center button or of the ring (MENU, play, next,
    /// previous), or a tap on Now Playing's cover, shuffle icon or repeat icon, taps first, then
    /// the store gets the press.
    func send(_ action: Action) {
        // CLA-461: a finger came down on the hold switch. In the dark nothing else works.
        if action == .wake { return wake() }
        if wakeGate.drops(action, dark: store.state.backlightDark, at: Dependencies.live.now()) { return }
        // CLA-455: with hold on, only the switch works. CLA-461: a press on the wheel feels as always.
        let held = holdGate.verdict(action, hold: store.state.hold)
        guard held == .pass else {
            tap(for: action)
            return locked(held)
        }
        switch action {
        case .holdHome: return holdHome()
        case .holdCenter: return holdCenter()
        default: break
        }
        tap(for: action)
        let shape = store.state.phoneScreen
        store.send(action)
        if case .screenShape = action { turnTap.turned(from: shape, in: store.state) }  // CLA-462
        haptics?.readyFirmer()  // the Haptics row may have changed to Medium or Strong
        // CLA-308: Cover Flow opened or its middle moved: its covers start loading now, not on
        // the next 250 ms tick.
        // CLA-306: not on each finger move (up to 120 a second): the store's `onFlowMoved` starts
        // them when the middle cover changes. A tap still does (on the middle cover it opens the panel).
        // CLA-370: nor on each move of the thumb's follow: `onFlowMoved` comes when the middle changes.
        let fingerMove = switch action {
        case .flowDrag, .flowLift, .wheelFollow, .wheelFollowEnd, .wheelThumb: true
        default: false
        }
        if store.state.coverFlowFrame != nil && !fingerMove { artwork.coverFlowMoved(in: store.state) }
    }

    /// The tap of an input. CLA-257: the cover tap as a center press. CLA-311: on the iPhone only Now
    /// Playing's two icons (and the album screen's) send shuffle and repeat (no keys on iOS). The wheel's
    /// sliders and the Settings rows change them in the reducer. #1240: the album screen's presses.
    private func tap(for action: Action) {
        switch HapticFeel.inputEvent(action, in: store.state, at: Dependencies.live.now()) {
        case .press?: haptics?.press()
        case .icon?: haptics?.iconTap()
        default: break
        }
    }

    #if SIM_WALK || (DEBUG && targetEnvironment(simulator))
    /// #1228 sound checks: the walk's finger on the skin. The skin's click first, as
    /// `PocketSkin.input` makes it (`clicksOnInput`), then `send`, with its tap.
    private func walkFinger(_ action: Action) {
        if PocketSkin.clicksOnInput(action, in: store.state) {
            Clicker.shared.click()
            SimWalkSound.click("skin")
        }
        send(action)
    }
    #endif

    /// CLA-278: a held MENU. The press tap comes only when it really went to the main menu. On a
    /// flow step it is one MENU, with no tap here, as a slow press had only its lift tap before.
    private func holdHome() {
        let from = store.state.top.screen.eventName, before = store.state.stack.count
        store.send(.holdHome)
        guard store.state.stack.count < before, store.state.top.screen == .main else { return }
        haptics?.press()
        PlayLog.shared.add("hold MENU: main menu from \(from)")
    }

    /// #809: a held center on Now Playing. One press tap when the add starts, as a held MENU
    /// has. A late hold (the song or screen changed) gets no tap and adds nothing.
    private func holdCenter() {
        guard store.state.centerHoldAdds else { return }
        haptics?.press()
        PlayLog.shared.add("hold center: add to library")
        store.send(.holdCenter)
    }

    private static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    }

    /// CLA-230: the share sheet with the log, over the top screen. Its first line: "myPod iPhone
    /// log, build N, date".
    private static func shareLog() {
        let date = Date().formatted(date: .abbreviated, time: .shortened)
        let text = "myPod iPhone log, build \(build), \(date)\n\n" + PlayLog.shared.text
        let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first { $0.isKeyWindow }
        guard var top = window?.rootViewController else { return }
        while let shown = top.presentedViewController { top = shown }
        let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = top.view  // only an iPad asks for one
        top.present(sheet, animated: true)
    }

    private static func open(_ page: String) {
        if let url = URL(string: page) { UIApplication.shared.open(url) }
    }
}

/// Offline main menu: the flag that says the downloaded music's large covers should go to disk.
/// A class, so the downloaded read's callback, made in `init` before `self` is ready, can set it.
@MainActor private final class OfflineCoversDue {
    var on = false
    /// The reads when the last run started; a change re-arms `on` (`OfflineCovers.rearm`).
    var ranWith: OfflineCovers.ReadKey?
}
