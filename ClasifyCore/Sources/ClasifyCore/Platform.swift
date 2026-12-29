/// CLA-202: the device that the app runs on. The app gives it to the `Store` at start; it is not
/// saved, and a reset or a log out keeps it. ClasifyCore has no `#if os`, so Linux CI tests both.
public enum Platform: Sendable {
    case mac, phone
    /// The Mac App Store version (CTO 14:47 JST 12-09): the Mac app with Apple Music and On This
    /// Mac only, no Spotify, no activation server and no beta. The `STORE` build gives it.
    case macStore
}

/// The wheel turn that starts Cover Flow's big letter (card AG): `steps` wheel steps within
/// `time` seconds. `oneWay`: a step in the other direction starts the count again.
public struct FastSpin: Equatable, Sendable {
    public var steps: Int
    public var time: Double
    public var oneWay: Bool

    /// Change 95: 6 steps within 0.4 s, so a normal quick turn does not start it. Either direction.
    public static let mac = FastSpin(steps: fastSpinSteps, time: fastSpinTime, oneWay: false)
    /// CLA-369: one full circle (15 steps of `ClickWheel.detent`, 24 degrees) within 1 s, one way.
    public static let phone = FastSpin(steps: 15, time: 1.0, oneWay: true)
    /// #1491: Artists, Albums and Songs on the iPhone: two full circles (30 steps) within 1.6 s, one way.
    public static let phoneLists = FastSpin(steps: 30, time: 1.6, oneWay: true)
}

/// CLA-202: what the platform has. The Mac has everything. The first iPhone version is Apple
/// Music with the 2D device only (plan "What changes on a phone"). Computed, never stored.
public struct Features: Equatable, Sendable {
    /// The services a person can use, in no order. More than one: the Service row and Pick Your Music.
    public var services: [MusicService]
    /// The menu bar icon: the Settings Menu Bar row, the tour's menu bar step, `.menuBarClick`.
    public var menuBar: Bool
    /// The 3D device: the tour's turn step, `.view3D` and `.deviceTurned`.
    public var views3D: Bool
    /// A volume change from outside the app (the iPhone's side buttons, `.volumeReported`)
    /// shows the Now Playing volume bar, as a wheel turn does (Jason's OK 15:18 JST 12-12).
    /// Not on the Mac: macOS shows its own picture for the volume keys.
    public var buttonVolumeBar: Bool
    /// The main menu's Search row (with `search.on`).
    public var search: Bool
    /// Activate (card BW) and its server checks. TestFlight and the App Store do this on the phone.
    public var activation: Bool
    /// The beta's end, its warning and the new-beta notice (Beta Soon, Ended, New; Get New Beta).
    public var betaNotices: Bool
    /// Card CX: About's "Report a Problem" row, in the Status row's place. Its press opens a
    /// new mail to feedback@getmypod.app; on the iPhone it shares the play log (CLA-230). The
    /// Mac has Report a Problem in its app menu.
    public var mailReport: Bool
    /// The Mac App Store version: the free songs, then Apple's in-app purchase on the pay screen
    /// (StoreKit), with a Restore line under the button.
    public var storePurchase: Bool
    /// The device color: setup's Pick Your Color and the Settings Color row. The phone's body is
    /// always black (Jason 13:52 JST 12-12), so on the phone Hello starts the login at once.
    public var colorChoice: Bool
    /// CLA-224: the iPhone's lock screen card while music plays, and its Settings row "Lock Screen".
    public var lockScreen: Bool
    /// CLA-202 (Jason 19:46 JST 12-12): after launch, the main lists (Albums, Songs, Playlists,
    /// Artists) are read quietly, so their first open shows rows at once. The phone only: iOS
    /// often ends the paused app, and each fresh start would show Loading on each first open.
    public var readAhead: Bool
    /// CLA-253 (decided by Jason 17:02 JST 12-13): on the iPhone, an Apple Music account with no
    /// subscription signs in and sees its own songs (bought or synced); with no songs its lists
    /// are empty. "Not subscribed" does not show there. The Macs stop at Not subscribed.
    public var noSubscriptionLogin: Bool
    /// CLA-269 (Jason 22:50 JST 12-13): the iPhone watches for a change of its Apple account
    /// while the app runs, and then reads the new account's library (`.accountChanged`). The
    /// Mac does nothing on that action.
    public var accountWatch: Bool
    /// CLA-272: Now Playing's audio quality mark (`AudioBadge`) and its Settings row "Audio
    /// Quality". The Mac shows neither, and its player reports no quality.
    public var audioBadge: Bool
    /// Jason's build OK 20:59 JST 12-26: Settings › Screen › Dark Mode (`DarkMode`), in the old
    /// Color row's place. The phone only.
    public var darkMode: Bool
    /// CLA-406 (Jason "let's build it" 22:26 JST 12-26): an artist opens its albums, with "All"
    /// on top (`Screen.artistAlbums`). The phone only. Tests turn it off with
    /// `AppState.artistAlbumsOff`.
    public var artistAlbums: Bool
    /// #1473 (Jason "ok build it" 22:37 JST 12-28): a fast wheel turn (`FastSpin.phoneLists`) jumps
    /// by letter in Artists, Albums and Songs. The phone only. Off since
    /// 2026-12-30 (Jason's OK 00:07 JST) until the cause of the mixed row text (CLA-414) is fixed. Tests
    /// turn it on with `AppState.newFastSpinOn`.
    public var letterLists: Bool
    /// CLA-226 (Jason 21:31 JST 12-14): the Settings "Screen On" row (was "Keep Screen On"). The phone only.
    public var keepScreenOn: Bool
    /// Card AX, change 175: "You’re in" for a beat after a login that worked. Not on the phone
    /// (CLA-276, Jason 00:28 JST 12-14): it goes on at once, as after the beat.
    public var youreInScreen: Bool
    /// Jason's OK 01:56 JST 12-14: while a song plays, 10 s with no input open Now Playing
    /// (`AppState.idleNowDue`). Not on the Mac.
    public var idleToNowPlaying: Bool
    /// CLA-275 (Jason 00:22 JST 12-14): the Settings "Log out" row. Not on the iPhone: there,
    /// a sign-in uses the phone's own Apple account, and an account change is read by itself
    /// (`accountWatch`). The log out itself stays (`.accountChanged`, No Songs' Pick Your Music).
    public var settingsLogOut: Bool
    /// #809 (Jason 08:17 JST 12-14): on the iPhone, the center held on Now Playing adds the
    /// playing Apple Music song to the library (`AppState.centerHoldAdds`), when the app gives
    /// the store a `LibraryWriter`. The Mac never writes to the library.
    public var libraryAdd: Bool
    /// The song and album lists' two-line rows that show at once: `trackRows` (5) on the Mac, 6
    /// on the iPhone (Jason's OK 01:48 JST 12-14, "iPhone lists 6 rows"). Activation keeps 5.
    public var twoLineRows: Int
    /// CLA-306 (Jason 09:20 JST 12-15): a finger drags, flicks and taps the Cover Flow strip
    /// (`.flowDrag`, `.flowLift`, `.flowTap`). The phone only.
    public var coverFlowSwipe: Bool
    /// CLA-337 (Jason 17:01 JST 12-15, "Let's build it"): a list, the song panel and Cover Flow
    /// show grey row shapes (and empty covers) with a light sweep while they load, in place of
    /// "Loading…" with a spinner. The phone only; the Mac keeps the message.
    public var loadingShapes: Bool
    /// CLA-347 (Jason "ok" 22:48 JST 12-15): Play or Shuffle Songs with the list not read opens
    /// Now Playing at once in its empty form (`Screen.nowLoading`), not the loading song list.
    /// The phone only; the Mac keeps the loading song list.
    public var playOpensNow: Bool
    /// CLA-353 (Jason "ok" 12-16): while a song is starting (`AppState.startAskedAt`), a Play
    /// press does not pause; the start goes on and the music comes. The phone only.
    public var playKeepsStart: Bool
    /// CLA-360 (Jason "ok" 14:46 JST 12-17): the Settings row "Brightness" and its screen, which dim
    /// the drawn screen (not the phone's own brightness). The phone only.
    public var brightness: Bool
    /// CLA-364: the app asks the screen for 120 Hz while a large move runs (`FrameRateRequest`).
    /// The phone only.
    public var fastFrames: Bool
    /// CLA-308 part 1 (Jason "Yes" 19:40 JST 12-17, Designer 2's mock A): a small copy of every
    /// Cover Flow cover in memory (`CoverFlowTiny`), drawn while the real cover is not in memory.
    /// The phone only.
    public var coverFlowTiny: Bool
    /// CLA-365 way A (Jason "Sure" 12-17, log only): the downloaded-only library read and the
    /// "downloaded:" play-log lines. The phone only.
    public var downloadedProbe: Bool
    /// CLA-369 (Jason "Ok" 21:30 JST 12-17): the wheel turn that starts Cover Flow's big letter.
    /// The phone: one full circle in one go (`FastSpin.phone`); the Mac: as before (`FastSpin.mac`).
    public var fastSpin: FastSpin
    /// #1491: how the big letter follows the thumb. Nil on the Mac, and on the iPhone since
    /// 2026-12-30 (as `letterLists`): Cover Flow's letter then works as in the store, one letter per
    /// step for `letterTime`. Tests turn it on with `AppState.newFastSpinOn`.
    public var letterThumb: LetterThumb?
    /// CLA-370 (Jason "ok" 23:51 JST 12-17, mock "New"): Cover Flow's strip follows the thumb on
    /// the wheel (`WheelFollow`). The phone only.
    public var coverFlowFollow: Bool
    /// CLA-365 (Jason "ok approved, build this" 01:57 JST 12-18): Offline Mode, the Settings row
    /// and the automatic offline after 3 s with no network; offline, the lists show downloaded
    /// music only (`PhoneOffline`). The phone only. The Mac keeps its own `AppState.offline`.
    public var offlineMode: Bool
    /// CLA-372 (Jason "ok, build this" 01:49 JST 12-18, Designer 2's mock): a screen with no list
    /// (empty, or the service cannot be reached) shows a mark and one line (`Labels.Message.mark`).
    /// The phone only; the Mac keeps its title and help line.
    public var messageMarks: Bool
    /// About's "Third-Party Licenses" row and its list (Jason 02:34-02:35 JST 12-18: "Like
    /// Spotify"). The Macs only: the iPhone links no librespot, and `License.all` lists
    /// librespot's parts. On the iPhone About has no such row and one step less.
    public var licenses: Bool
    /// Jason "Go with A and build" 03:31 JST 12-18 (Designer 2's spec): the Settings row "Wheel"
    /// picks the click wheel's color (`WheelColor`). The phone only; the Mac's wheel follows its body.
    public var wheelColor: Bool
    /// CLA-408 (Jason "lets build it" 23:23 JST 12-26): the device draws its build (`BodyBuild`),
    /// not the wheel's color. Off for everyone; tests turn it on with `AppState.bodyBuildTest`. No
    /// Settings row and no saved value yet: Jason is still shaping the menu. The phone only.
    public var bodyBuild: Bool
    /// Designer 3's haptics test build spec (Jason 👍 00:48 JST 12-19): Settings › Wheel ›
    /// Haptics sets the taps (`HapticsLevel`), and Clicker the sound only. The phone only; the
    /// Mac's Clicker keeps both.
    public var haptics: Bool
    /// CLA-373 (Jason "Perfect. I like this one. Go build this." 03:40 JST 12-18): Settings in
    /// groups (Music, Screen, Wheel). The phone only; the Mac keeps its flat list.
    public var settingsGroups: Bool
    /// The iPhone first run "Fade in" (Jason's build OK 05:55 JST 12-18, mock 26): after Allow a pen
    /// of light writes "Music" with the person's covers, then the main menu fades in. The phone
    /// only; tests turn it off (or on) with `AppState.firstRunFadeOn`.
    public var firstRunFade: Bool
    /// Move-120 plan 3 (Jason "Yes quite smooth" 14:23 JST 12-19, build 138: 32-34 drawn steps of
    /// ~35 ticks, was 16): the push, the pop and the doors take their place from the app's own
    /// 120 Hz clock (`MoveDriver`), not from SwiftUI's animation, which the phone draws at 60. The
    /// phone only; the Mac moves as before.
    public var clockMoves: Bool
    /// Flow glide 120 (CTO-approved plan 19-12): the Cover Flow strip (thumb follow, coast and
    /// glide) takes its place from the same clock, with the same curves. Its own switch, so a
    /// strip fault never turns the screen moves' clock off. The phone only.
    public var clockStrip: Bool
    /// #1312, #1360: the founder look on the iPhone About (`AppState.founderEdition`), for those
    /// who got the app before `Founder.cutoff`. The phone only; the Mac never shows it.
    public var founderEdition: Bool
    /// #1425 (Jason "Do it" 10:07 JST 12-27, Designer 2's mock): the first read of a list gives its
    /// names after at most `CatalogCoverReader.coverWait`, and the covers come after them
    /// (`.coversFound`). The phone only; tests turn it off with `AppState.listFirstOff`.
    public var listFirst: Bool
    /// #1453 (Jason 17:07 JST 12-27): a library song with no cover from Apple's image server shows
    /// the picture stored with it (`OwnCovers`). A server cover goes first. The phone only: the
    /// Mac's own path (`LibraryCovers`) stays as it is.
    public var ownCovers: Bool

    public init(_ platform: Platform) {
        let mac = platform != .phone
        services = switch platform {
        case .mac: MusicService.allCases
        case .macStore: [.appleMusic, .local]  // in the order of `MusicService.next`
        case .phone: [.appleMusic]
        }
        (menuBar, views3D, search) = (mac, mac, mac)
        buttonVolumeBar = !mac
        // Only the website's Mac app has our server's activation and the beta. The store app's
        // Report a Problem opens a mail, as on the phone.
        (activation, betaNotices) = (platform == .mac, platform == .mac)
        mailReport = platform != .mac
        storePurchase = platform == .macStore
        colorChoice = mac
        lockScreen = !mac
        readAhead = !mac
        noSubscriptionLogin = !mac
        accountWatch = !mac
        audioBadge = !mac
        darkMode = !mac
        artistAlbums = !mac
        letterLists = false
        bodyBuild = false
        keepScreenOn = !mac
        youreInScreen = mac
        idleToNowPlaying = !mac
        settingsLogOut = mac
        libraryAdd = !mac
        twoLineRows = mac ? trackRows : 6
        coverFlowSwipe = !mac
        loadingShapes = !mac
        playOpensNow = !mac
        playKeepsStart = !mac
        brightness = !mac
        fastFrames = !mac
        coverFlowTiny = !mac
        downloadedProbe = !mac
        fastSpin = mac ? .mac : .phone
        letterThumb = nil
        coverFlowFollow = !mac
        offlineMode = !mac
        messageMarks = !mac
        licenses = mac
        wheelColor = !mac
        haptics = !mac
        settingsGroups = !mac
        firstRunFade = !mac
        clockMoves = !mac
        clockStrip = !mac
        founderEdition = !mac
        listFirst = !mac
        ownCovers = !mac
    }

    public var serviceChoice: Bool { services.count > 1 }

    /// Flow glide 120, 60 Hz fault (build 140, Low Power Mode: the strip moved 20 times a second,
    /// 25 on 139): the strip takes its place from the clock only on a screen that draws above 60
    /// Hz now. At 60 Hz (Low Power Mode, no ProMotion, or `screenMax` unknown) it moves as on 139,
    /// on SwiftUI's schedule. `period`: the display link's frame time at its last tick, if it ran;
    /// over 1/90 s the screen draws at 60 (also when heat holds it there).
    public static func stripOnClock(screenMax: Int, lowPower: Bool, period: Double? = nil) -> Bool {
        !lowPower && screenMax > 60 && (period.map { $0 < 1.0 / 90 } ?? true)
    }

    /// The Settings Service row's next value: `MusicService.next`, past the services that this
    /// platform does not have.
    public func service(after service: MusicService) -> MusicService {
        var next = service.next
        while !services.contains(next) && next != service { next = next.next }
        return next
    }
}

extension AppState {
    public init(platform: Platform) {
        self.init()
        self.platform = platform
    }

    public var features: Features {
        var features = Features(platform)
        if artistAlbumsOff { features.artistAlbums = false }
        if platform == .phone && bodyBuildTest { features.bodyBuild = true }
        if platform == .phone && newFastSpinOn { (features.letterLists, features.letterThumb) = (true, LetterThumb()) }
        if listFirstOff { features.listFirst = false }
        if platform == .phone && phoneScreen == .short { features.twoLineRows = trackRows }  // the Duo's outer display
        return features
    }

    /// The screen that the music service's login prompt shows over: Pick Your Music, or with one
    /// service (no pick) the color pick, whose press starts the login. On the phone, with no
    /// color pick either, Hello, whose press starts the Apple Music login.
    var promptScreen: Screen { features.serviceChoice ? .pickMusic : features.colorChoice ? .color : .hello }
}
