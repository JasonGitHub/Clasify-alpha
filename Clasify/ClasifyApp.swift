import AppKit
import ClasifyAppleMusic
import ClasifyCore
import ClasifyShell
import ClasifySkins
import QuartzCore
import os
import SwiftUI

/// #836: the Mac's copy of the play log lines in the system log.
private let playLogEcho = Logger(subsystem: AppID.bundle, category: "playlog")

/// The app: only the device shows. The window has no frame and a clear background, and it
/// moves when you drag the device. Minimum macOS is 15 for this plain window style (CLA-81).
@main
struct PlainWindowApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("myPod", id: DeviceWindow.id) {
            DeviceRoot { AppContent(model: model) }
                .containerBackground(.clear, for: .window)
                .gesture(WindowDragGesture())
                .background(WindowShadowOff())
        }
        .windowStyle(.plain)
        .windowResizability(.contentSize)
        // CLA-142: the first place, with no saved frame: the device at the screen's center. A
        // saved frame (the place it was left) still wins.
        .defaultWindowPlacement { [margin = DeviceWindow.margin] content, context in
            let size = content.sizeThatFits(.unspecified)
            let origin = FirstWindowPlace.origin(visible: context.defaultDisplay.visibleRect, window: size, margin: margin)
            return WindowPlacement(x: origin.x, y: origin.y, width: size.width, height: size.height)
        }
        .windowBackgroundDragBehavior(.enabled)
        .commands { CloseCommands(model: model); DebugCommands(model: model); HelpCommands() }
        HowToUseWindow()
    }
}

/// Help › How to Use Clasify (card BC, change 152): a small window with the wheel's actions
/// and their keys. One window: a second click brings it to the front.
struct HowToUseWindow: Scene {
    static let id = "how-to-use"

    var body: some Scene {
        Window(HowToUse.title, id: Self.id) { HowToUse(menuBar: HintsTrial.on) }
            .windowResizability(.contentSize)
    }
}

#if !STORE  // the store app has no server report (Activation/ is not in it)
/// CLA-166, card CG (381-385): Help › Report a Problem. An AppKit window
/// (`ReportProblemPanel`), exactly the size of the view; it opens next to the device. One
/// window: a second click brings it to the front.
@MainActor
enum ReportProblemWindow {
    private static var window: NSWindow?

    static func show() {
        if let window, window.isVisible || window.isMiniaturized {  // a minimized draft comes back (Codex on #370)
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }
        // CG.3 (396): the screen follows the activation now; an open window keeps its screen.
        let window = ReportProblemPanel.make(activated: ProblemReporter.shared.activated()) { text, writeBack in
            ProblemReporter.shared.send(text, writeBack: writeBack)
        }
        place(window)
        self.window = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    /// 16 pt to the right of the device, top edges in line; with no room there, to its left.
    /// Always inside the screen's visible frame. With no device showing, the screen's center.
    private static func place(_ window: NSWindow) {
        guard let device = DeviceWindow.device, device.isVisible, let screen = device.screen ?? NSScreen.main else { return window.center() }
        let margin = DeviceWindow.margin, room = DeviceWindow.room
        let left = device.frame.minX + margin.leading + room.leading
        let right = device.frame.maxX - margin.trailing - room.trailing
        let top = device.frame.maxY - margin.top - room.top
        let size = window.frame.size, visible = screen.visibleFrame
        var x = right + 16
        if x + size.width > visible.maxX { x = left - 16 - size.width }
        x = min(max(x, visible.minX), visible.maxX - size.width)
        let y = min(max(top - size.height, visible.minY), visible.maxY - size.height)
        window.setFrameOrigin(NSPoint(x: x, y: y))
    }
}
#endif

/// The skin, or the temporary test window while the skin is new.
struct AppContent: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        content.onAppear {
            let openWindow = openWindow
            DeviceWindow.open = { openWindow(id: DeviceWindow.id) }
        }
    }

    @ViewBuilder private var content: some View {
        if model.showsTestWindow || model.store == nil {
            TestWindow(store: model.store)
                .background(Color(nsColor: .windowBackgroundColor))
        } else if let store = model.store {
            K3DSpikeSkin(store: store, artwork: model.artwork.artwork)
        }
    }
}

/// Builds the app's one store. The library and the player share one librespot client,
/// so they use one bridge and one Spotify session.
@MainActor @Observable
final class AppModel {
    let store: Store?
    /// CLA-303: the reducer's clock and dice, and whether the main menu's covers move: Reduce
    /// Motion is off and a window of the app shows (not hidden, not fully covered).
    static let env: Dependencies = {
        var env = Dependencies.live
        env.artMoves = {
            MainActor.assumeIsolated {  // the Store runs the reducer on the main actor
                !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && !NSApp.isHidden
                    && NSApp.windows.contains { $0.isVisible && $0.occlusionState.contains(.visible) }
            }
        }
        return env
    }()
    /// CLA-191: the test switch for the test window, UserDefaults `testwindow.on`, off by
    /// default. Read once at launch, like `search.on`. Clasify never writes it.
    let testWindowOn = UserDefaults.standard.bool(forKey: "testwindow.on")
    private var testWindowShown = false
    /// TEMPORARY: shows TestWindow in place of the skin. Never true with the switch off.
    var showsTestWindow: Bool {
        get { testWindowShown }
        set { testWindowShown = newValue && testWindowOn }
    }
    /// The album covers that the skin draws.
    // CLA-202: the shared loader; Apple Music library covers come from the Mac's iTunesLibrary.
    let artwork = ArtworkLoader(libraryImage: AppleMusicArt.libraryImage)
    @ObservationIgnored private var ticker: Task<Void, Never>?
    /// TEST: trackpad ticks that follow the wheel.
    @ObservationIgnored private var haptics: Haptics?
    #if !STORE
    /// Logs in again in the background when the librespot session drops.
    @ObservationIgnored private var keeper: SessionKeeper?
    #endif
    /// Sends the Mac's battery to the store, for the title bar.
    @ObservationIgnored private var battery: BatteryWatcher?
    /// CLA-162: where the device window is, for `day_active`.
    @ObservationIgnored private var windowWatcher: WindowWatcher?
    /// CLA-97: the beta events to PostHog.
    @ObservationIgnored private var sender: BetaSender?
    @ObservationIgnored private var diagnostics: BetaDiagnostics?
    /// Card AN.1 (CLA-43): the menu bar icon that shows and hides myPod.
    @ObservationIgnored private var menuBarIcon: MenuBarIcon?

    #if E2E
    @ObservationIgnored private var e2e: E2ETest?
    #endif
    #if STORE
    /// The Mac App Store version: Apple's in-app purchase.
    @ObservationIgnored private var unlock: StoreUnlock?
    #endif

    init() {
        #if STORE
        // The Mac App Store version: no Spotify (librespot is not in this build), no activation
        // server, no beta (`Features(.macStore)`).
        let platform = Platform.macStore
        #else
        let platform = Platform.mac
        guard let client = LibrespotClient() else {
            store = nil
            return
        }
        // CLA-195: the `artists.popular` test switch, on when not set. Clasify never writes it.
        let popularArtists = UserDefaults.standard.object(forKey: "artists.popular") as? Bool ?? true
        let library = LibrespotLibrary(client: client, popularArtists: popularArtists)
        let player = SpotifyConnectPlayer(client: client, library: library)
        #endif
        Self.echoPlayLog()
        // CLA-202: the shared Apple Music code gets the Mac's library covers and volume. Set
        // before the store exists, so before any Apple Music read.
        AppleMusicReads.covers = AppleMusicArt.shared
        let appleMusic = AppleMusicPlayer(volume: MacVolume())
        let saved = ClasifyCore.Settings(from: UserDefaults.standard).service
        let features = Features(platform)
        let service = features.services.contains(saved) ? saved : features.services[0]  // as the Store reads it
        // CLA-179: On This Mac plays inside myPod. One `LocalLibrary` reads the Music app library
        // for the lists and gives `LocalPlayer` the files. Neither reads the library before On This Mac is picked.
        let localLibrary = LocalLibrary()
        let local = LocalPlayer(source: localLibrary)
        let appleMusicLibrary = AppleMusicLibrary(covers: AppleMusicArt.shared)
        #if STORE
        // No Spotify player or library: Apple Music stands in Spotify's place, which the store
        // app never picks (its services are Apple Music and On This Mac).
        let services = ServicePlayer(spotify: appleMusic, appleMusic: appleMusic, local: local, service: service)
        let libraries = ServiceLibrary(spotify: appleMusicLibrary, appleMusic: appleMusicLibrary, local: localLibrary, service: service)
        let store = Store(
            player: services, library: libraries, state: FrameTest.on ? FrameTest.state() : AppState(),
            env: Self.env, settings: UserDefaults.standard, platform: platform)
        #else
        let services = ServicePlayer(spotify: player, appleMusic: appleMusic, local: local, service: service)
        let libraries = ServiceLibrary(spotify: library, appleMusic: appleMusicLibrary, local: localLibrary, service: service)
        let activator = ServerActivator()
        // CLA-171: the newest DMG, from the beta feed; a launch build has its own feed and page.
        let launchBuild = BetaSignature.launchBuild
        let betaLink = BetaDownloadLink(page: launchBuild ? BetaSignature.launchPage : BetaSignature.downloadPage)
        #if E2E
        // The e2e test build only (E2ETest.swift): a fake library and player, and the test feed.
        let feed = BetaFeedLive(link: betaLink, latest: E2EConfig.feed)
        let e2ePlayer = E2EPlayer()
        let store = Store(
            player: e2ePlayer, library: E2ELibrary(), state: AppState(), env: Self.env, settings: UserDefaults.standard,
            betaFeed: feed, activator: activator)
        e2ePlayer.send = { [weak store] action in store?.send(action) }
        #else
        let feed = BetaFeedLive(link: betaLink, latest: launchBuild ? BetaFeedLive.launch : BetaFeedLive.beta)
        // CLA-196: the window frame test opens on Settings (`FrameTest`).
        let store = Store(
            player: services, library: libraries, state: FrameTest.on ? FrameTest.state() : AppState(), env: Self.env,
            settings: UserDefaults.standard, betaFeed: feed, activator: activator)
        #endif
        #endif
        // CLA-202: one reread after a catalog cover read that still failed, so covers fill.
        appleMusicLibrary.onRereadForCovers = { [weak store] in store?.send(.libraryStale) }
        // CLA-97: the beta events go to the sender, before the first action. The person is the
        // account ID from the activation answer, in memory only.
        let sender = BetaSender(person: { [weak store] in store?.state.activation.account })
        store.onBetaEvent = { [weak sender] event in sender?.take(event) }
        store.send(.analyticsOn(sender.on))
        store.send(.hintsTrial(HintsTrial.on))  // CLA-163, card CE.1: the menu bar step of the tour
        sender.start()
        // CLA-182: a normal quit sends today's numbers and gives them about 2 s to go out.
        // CLA-189: the same window waits for the pause of our Spotify music, if one went out.
        #if STORE
        let spotifyPause: @MainActor () -> Task<Void, Never>? = { nil }  // no Spotify music to pause
        #else
        let spotifyPause: @MainActor () -> Task<Void, Never>? = { [weak player] in player?.quitting }
        #endif
        Self.connectQuit(store: store, sender: sender, spotifyPause: spotifyPause)
        #if STORE
        // Leaving Settings with another service: Apple Music or On This Mac.
        store.onSetService = { [weak services, weak libraries] service in
            services?.service = service
            libraries?.service = service
        }
        // Card CX: About's Report a Problem opens a new mail, as on the phone.
        store.onOpenMail = { Self.openFeedbackMail() }
        // The unlock: StoreKit says owned or not at the start and at each update.
        let unlock = StoreUnlock(store: store)
        store.onBuyApp = { [weak unlock] flow in unlock?.buy(flow: flow) }
        store.onRestoreApp = { [weak unlock] flow in unlock?.restore(flow: flow) }
        self.unlock = unlock
        #else
        // CLA-140: every launch asks the server, also with no device ID yet, so a Mac that was
        // turned off locks again. CLA-156: always, in every build (no switch).
        if !FrameTest.on { store.checkActivationAtLaunch() }  // CLA-196: the frame test stays on Settings
        // Card BW: the page with its one-time code opens in the browser.
        store.onOpenActivatePage = { page in
            if let url = URL(string: page) { NSWorkspace.shared.open(url) }
        }
        // Leaving Settings with another service (card BM, change 260). The reducer sends this
        // before the new service logs in, so every later call goes to the new one.
        store.onSetService = { [weak services, weak libraries, weak player, weak store] service in
            services?.service = service
            libraries?.service = service
            // The hidden Spotify app does not run while Apple Music or On This Mac is active (CLA-103).
            if service != .spotify { player?.quitApp() }
            // The real check, for both services: Pick Your Music orders its rows from it
            // (CLA-103). The reducer opens the Spotify App screen (card BB) only on Spotify.
            store?.send(.spotifyAppFound(Self.spotifyAppInstalled))
        }
        player.send = { [weak store] action in store?.send(action) }
        #endif
        appleMusic.send = { [weak store] action in store?.send(action) }
        local.send = { [weak store] action in store?.send(action) }
        local.isPlaying = { [weak store] in store?.state.isPlaying ?? false }  // #445: the Play/Pause key reads the store
        self.store = store
        self.sender = sender
        diagnostics = BetaDiagnostics { [weak store] in store?.send($0) }  // CLA-97 (A4): crash and hang reports
        let haptics = Haptics(store: store)
        store.onWheelStep = { [weak haptics] in haptics?.step() }
        Self.connectPages(store: store)
        // Card BI v2: "Get New Beta" opens the download page; "Quit" on the ended beta quits.
        // CLA-171: it downloads the newest DMG directly when the beta feed named a good one.
        #if !STORE
        store.onGetNewBeta = { NSWorkspace.shared.open(betaLink.target) }
        #endif
        store.onQuit = { NSApplication.shared.terminate(nil) }
        // Card AN.1 (CLA-43): the menu bar icon, and the window's fade in and out.
        store.onShowWindow = { DeviceWindow.show() }
        store.onHideWindow = { DeviceWindow.hide() }
        menuBarIcon = MenuBarIcon(store: store)
        self.haptics = haptics
        #if !STORE
        let keeper = SessionKeeper(client: client, library: library, player: player, store: store)
        player.reconnect = { [weak keeper] force in await keeper?.reconnect(force: force) ?? false }
        player.mayRaise = { [weak store] in store?.state.browserLeads != true }  // CLA-153
        self.keeper = keeper
        #endif
        battery = BatteryWatcher(store: store)
        windowWatcher = WindowWatcher(store: store)  // CLA-162
        #if !STORE
        ProblemReporter.shared.service = { [weak store] in store?.state.service.rawValue ?? "" }  // CLA-166
        ProblemReporter.shared.activated = { [weak store] in store?.state.activated ?? false }  // CG.3
        #endif
        Self.checkWhenActive(store: store)
        // Setup shows the Spotify App screen (card BB) only when the app is missing and Spotify
        // is the service. Pick Your Music puts Spotify on top only when it is found (CLA-103).
        #if !STORE
        store.send(.spotifyAppFound(Self.spotifyAppInstalled))
        store.send(.betaBuild(BetaSignature.read()))  // card BI v2: before the login, so an ended beta shows only its end
        // Paid flow: the "Open myPod" link (`mypod://open?k=KEY`). Codex on #609: after the
        // build is known, so a held link meets a launch build; after the launch's status check.
        AppDelegate.openKey = { [weak store] key in store?.send(.openKey(key)) }
        #endif
        if let ms = BetaSender.msSinceProcessStart() { store.send(.appStarted(ms: ms)) }  // CLA-97: the window shows now
        if !FrameTest.on { store.send(.launch) }  // restores the stored login. CLA-196: not in the frame test
        if FrameTest.on { FrameTest.start() }
        #if E2E
        e2e = E2ETest.start(store: store, link: betaLink)
        #endif
        // CLA-97: a normal quit saves the exact day count and ends open 3D views. CLA-182: it
        // runs in `AppDelegate.applicationShouldTerminate` (`AppDelegate.quit`), before the quit.
        // The reducer's timers run on .tick, which this loop sends when `AppState.tickDue(at:)` says so.
        // The same loop starts the player's pre-warm when a sign-in or a restore succeeds,
        // and resets the player when the session signs out.
        #if STORE
        let spotifyWarm: @MainActor @Sendable (Bool) -> Void = { _ in }  // no Spotify
        #else
        let spotifyWarm: @MainActor @Sendable (Bool) -> Void = { [weak player] on in if on { player?.prewarm() } else { player?.reset() } }
        #endif
        ticker = Self.startBeat(store: store, artwork: artwork, spotifyWarm: spotifyWarm)
    }

    /// The play log in the system log, only with the test flag. Before the store exists.
    private static func echoPlayLog() {
        // #836 (Jason "ok" 13:03 JST 12-14): with the test flag `playlog.on` (read only, never
        // written; `defaults write com.cappyai.mypod playlog.on -bool true`), the play log runs
        // on the Mac too, and each line goes to the system log at the info level (memory only,
        // not kept on disk), for `log stream --level info --predicate 'subsystem ==
        // "com.cappyai.mypod" AND category == "playlog"'`. A line with a song or playlist name
        // stays private there. Nothing is shown or sent. Off by default: the log lines cost
        // enough to move a frame in the frame test. Remove the flag before 1.0.
        if UserDefaults.standard.bool(forKey: "playlog.on") {
            PlayLog.shared.start { line, names in
                if names { playLogEcho.info("\(line, privacy: .private)") } else { playLogEcho.info("\(line, privacy: .public)") }
            }
        }
    }

    /// What a normal quit does before the app ends (`AppDelegate.quit`).
    private static func connectQuit(store: Store, sender: BetaSender, spotifyPause: @escaping @MainActor () -> Task<Void, Never>?) {
        AppDelegate.quit = { [weak store, weak sender] done in
            store?.send(.willQuit(openSeconds: BetaSender.msSinceProcessStart().map { Double($0) / 1000 }))
            let flush = sender?.waiting == true ? sender : nil
            let pause = spotifyPause()
            guard flush != nil || pause != nil else { return false }
            Task { @MainActor in
                let flushing = Task { await flush?.flush(within: 2) }  // at the same time as the pause
                await pause?.value
                await flushing.value
                done()
            }
            return true
        }
    }

    /// The buttons that open a web page or System Settings.
    private static func connectPages(store: Store) {
        #if !STORE
        // Card BB: "Get Spotify App" opens Spotify's download page in the browser.
        store.onGetSpotifyApp = {
            if let url = URL(string: "https://www.spotify.com/download/mac/") { NSWorkspace.shared.open(url) }
        }
        #endif
        // Card AX, screen 135: "Get Premium" opens Spotify's Premium page in the browser. On
        // Apple Music, "Get Apple Music" opens Apple's page (card BM, change 259).
        store.onGetPremium = { [weak store] in
            let page = store?.state.service == .appleMusic ? "https://www.apple.com/apple-music/" : "https://www.spotify.com/premium/"
            if let url = URL(string: page) { NSWorkspace.shared.open(url) }
        }
        // Card BM, change 258: "Open Settings" opens Privacy & Security > Media & Apple Music.
        store.onOpenPrivacy = {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Media") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    /// What the app asks again each time it comes to the front.
    private static func checkWhenActive(store: Store) {
        // A change made in the Spotify app shows when the user comes back to Clasify.
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak store] _ in
            // The queue is .main, so this runs on the main actor.
            MainActor.assumeIsolated {
                store?.send(.activated)
                store?.send(.checkActivation)  // CLA-146: back from the mail, the Activate screen asks at once
            }
        }
    }

    /// The app's beat: it runs until the store is gone.
    private static func startBeat(
        store: Store, artwork: ArtworkLoader, spotifyWarm: @escaping @MainActor @Sendable (Bool) -> Void
    ) -> Task<Void, Never> {
        Task { [weak store, artwork] in
            var beat = Beat()  // tech debt step 2: the beat's rules and order are in the core
            while !Task.isCancelled {
                let asleep = FrameTest.on ? CACurrentMediaTime() : 0
                try? await Task.sleep(for: Beat.every)
                // CLA-299, log only with `frametest.on`: a beat more than 100 ms later than due.
                if FrameTest.on {
                    let (whole, atto) = Beat.every.components
                    let due = asleep + Double(whole) + Double(atto) / 1e18, late = CACurrentMediaTime() - due
                    if late > 0.1 { FrameTest.log("beatLate due=\(String(format: "%.4f", due)) ms=\(String(format: "%.0f", late * 1000))") }
                }
                guard let state = store?.state else { return }
                let started = FrameTest.on ? CACurrentMediaTime() : 0  // #941 frametest: is a beat in a switch start?
                let steps = beat.mac(state, now: Dependencies.live.now())
                for step in steps {
                    switch step {
                    case .send(let action): store?.send(action)
                    case .spotifyWarm(let on): spotifyWarm(on)
                    case .lookForSpotifyApp: store?.send(.spotifyAppFound(Self.spotifyAppInstalled))
                    case .raiseWindow: DeviceWindow.raise()
                    case .prefetchCovers: artwork.prefetchNext(in: state)
                    case .rememberCovers, .updateLockCard, .backlight, .keepAwake, .batteryLog, .badgeLog: break  // the phone's
                    }
                }
                // Log only, with `frametest.on`: the beat's start on the log's clock, its steps and length.
                FrameTest.log("beat start=\(String(format: "%.4f", started)) steps=\(steps.count) "
                    + "ms=\(String(format: "%.2f", (CACurrentMediaTime() - started) * 1000))")
            }
        }
    }

    /// The Spotify desktop app is on this Mac. Launch Services finds it by its bundle ID; this
    /// does not start it.
    static var spotifyAppInstalled: Bool {
        #if STORE
        false  // the store app has no Spotify
        #else
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: SpotifyConnectPlayer.bundleID) != nil
        #endif
    }

    /// Card CX: a new mail to feedback@getmypod.app (the store app's Report a Problem).
    static func openFeedbackMail() {
        if let url = URL(string: "mailto:feedback@getmypod.app") { NSWorkspace.shared.open(url) }
    }
}
