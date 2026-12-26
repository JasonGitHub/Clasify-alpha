import Foundation

/// The music service that Clasify plays from. One service is active at a time (CLA-103): no
/// mixed lists or queues.
public enum MusicService: String, CaseIterable, Sendable {
    case spotify = "Spotify", appleMusic = "Apple Music"
    /// CLA-179, card CR: the songs of the Music app library on this Mac.
    case local = "On This Mac"

    /// The next value of the Settings "Service" row, in a loop (card BM, change 256; card CR):
    /// Spotify, Apple Music, then On This Mac.
    public var next: MusicService {
        switch self {
        case .spotify: .appleMusic
        case .appleMusic: .local
        case .local: .spotify
        }
    }
}

/// The settings that stay after a restart: Shuffle, Repeat, Color (the device color),
/// Clicker, Now Playing Bar, Menu Bar and Service, whether the first launch setup ended, and the first-time hints
/// that ended (card BA). CLA-219: a saved `settings.albumArt` value is ignored (not read, not deleted).
public struct Settings: Equatable, Sendable {
    public var shuffle = false
    public var repeatMode = RepeatMode.off
    /// CLA-223: what the Songs list and Shuffle Songs use (Apple Music). All by default (Jason
    /// 18:23 JST 12-12): an absent key is All.
    public var songsScope = SongsScope.all
    /// Black by default (Jason 15:33 JST 11-22). A Mac that set up with no saved color keeps
    /// Silver, the default it set up on.
    public var deviceColor = DeviceColor.black
    /// CLA-196: the test flag `body.on` (read only), the Body setting and the color while the
    /// body is the Nano (`settings.nanoColor`, which can hold a Nano-only color; `deviceColor`
    /// stays Black or Silver). Saved only with the flag on, so with it off nothing new is written.
    public var bodyOn = false
    public var body = DeviceBody.classic
    public var nanoColor = DeviceColor.black  // CLA-196 (Jason 01:29 JST 12-04): the Nano starts Black
    public var clicker = true
    /// CLA-224: the iPhone's lock screen card.
    public var lockScreen = false  // CLA-357: Off by default; a saved value stays
    /// CLA-272: the iPhone's Audio Quality setting. Show by default. Saved only as "false"
    /// (Hide): Show removes the key, so a Mac, which has no such row, writes nothing new.
    public var audioQuality = true
    /// CLA-227: the iPhone's Screen setting, saved as "Blue" or "White". Nil: never chosen
    /// (no key, or an unknown value), which the phone shows as White (Jason 17:34 JST 12-14).
    /// The Mac, which has no such row, keeps nil, so it writes nothing new.
    public var screenGlass: ScreenGlass?
    /// The iPhone's Dark Mode setting. Saved only as "On" or "Off": Auto removes the key, so a
    /// Mac, which has no such row, writes nothing new. No key or an unknown value reads as Auto.
    /// The old `screenGlass` value is not used for it (Jason "ok" 21:01 JST 12-26).
    public var darkMode = DarkMode.auto
    /// CLA-226: the iPhone's Keep Screen On setting. Off by default. Saved only as "true": Off
    /// removes the key, so a Mac, which has no such row, writes nothing new.
    public var keepScreenOn = false
    /// CLA-360: the iPhone's drawn screen brightness, 0 to 100. Saved only below 100.
    public var brightness = 100
    /// CLA-365: the iPhone's Offline Mode setting. Off by default. Saved only as "true": Off
    /// removes the key, so a Mac, which has no such row, writes nothing new.
    public var offlineMode = false
    /// The iPhone's Wheel setting. Saved only when not Black: Black removes the key, so existing
    /// installs and the Mac, which has no such row, write nothing new; an unknown value reads as Black.
    public var wheelColor = WheelColor.black
    /// CLA-408: the iPhone's body and custom colors. Nil when nothing is saved (the phone shows
    /// Invisible), and with `Features.bodyBuild` off and on the Mac: then `save` leaves the 4 keys.
    public var phoneBody: PhoneBody?
    /// The iPhone's Haptics setting. Saved only when not Light (today's taps): Light removes the
    /// key, so existing installs and the Mac, which has no such row, write nothing new; an unknown
    /// value reads as Light. No migration from Clicker (Jason 00:49 JST 12-19): everyone starts at Light.
    public var haptics = HapticsLevel.light
    /// CLA-220: the Cover Flow setting (Apple Music).
    public var coverFlowShows = CoverFlowShows.all
    /// CLA-259: what an artist opens as (Apple Music). My songs by default: an absent key.
    public var artistShows = ArtistShows.mySongs
    /// Card AN.1 (CLA-43, change 346): the menu bar icon that shows and hides myPod. On by default.
    public var menuBar = true
    public var service = MusicService.spotify
    /// CLA-183: the test switch for Search on the device, UserDefaults `search.on`, off by
    /// default. Read only: Clasify never writes it.
    public var searchOn = false
    public var setupDone = false
    public var hintsDone: Set<Hint> = []
    public var tourOn = false
    public var tourHides: [Hint: Int] = [:]
    /// The beta whose warning showed, by its signing time (card BI v2, change 233).
    public var betaWarned: Double?
    /// The newest beta build that a check found, and the newest whose notice showed (card BV).
    public var newBeta: Int?, betaNoticed: Int?
    /// `newBeta` and `betaNoticed` came from the launch feed (a launch build), not the beta feed.
    public var noticeLaunch = false
    /// CLA-140: this Mac activated (`AppState.activated`).
    public var activated = false
    /// Paid flow: `AppState.freeSongs`.
    public var freeSongs: [String] = []
    /// Paid flow: `AppState.freeSeconds`.
    public var freeSeconds = 0.0
    /// Paid flow: `AppState.signOutPending`.
    public var signOutPending = false
    /// The device arrived once, at the first launch ever (card BR, change 288). True by default;
    /// a store with no saved value gives false, so a new Mac sees the arrival once.
    public var arrived = true
    /// CLA-97: `AppState.firstLaunchAt` and `AppState.firstSongSent`.
    public var firstLaunchAt: Double?
    public var firstSongSent = false
    /// CLA-181: `AppState.hintStartSent`.
    public var hintStartSent = false
    /// CLA-186: `AppState.firstStepsSent`.
    public var firstSteps: Set<FirstStep> = []
    /// CLA-97: `AppState.lastBuild`.
    public var lastBuild: Int?
    /// CLA-97: `AppState.today`.
    public var today: DayUse?

    public init() {}

    /// The keys in the settings store. Each value is a string: "true" or "false", or a raw value.
    enum Key {
        static let shuffle = "settings.shuffle"
        static let repeatMode = "settings.repeat"
        static let songsScope = "settings.songs"
        static let deviceColor = "settings.deviceColor"
        static let bodyOn = "body.on"
        static let body = "settings.body"
        static let nanoColor = "settings.nanoColor"
        static let clicker = "settings.clicker"
        static let lockScreen = "settings.lockScreen"
        static let audioQuality = "settings.audioQuality"
        static let screenGlass = "settings.screenGlass"
        static let darkMode = "settings.darkMode"
        static let keepScreenOn = "settings.keepScreenOn"
        static let brightness = "settings.brightness"
        static let offlineMode = "settings.offlineMode"
        static let wheelColor = "settings.wheelColor"
        static let bodyBuild = "settings.bodyBuild"
        static let customShell = "settings.customShell"
        static let customWheel = "settings.customWheel"
        static let customText = "settings.customText"
        static let haptics = "settings.haptics"
        static let coverFlowShows = "settings.coverFlow"
        static let artistShows = "settings.artists"
        static let menuBar = "settings.menuBar"
        static let service = "settings.service"
        static let searchOn = "search.on"
        static let setupDone = "setup.done"
        static let hintsDone = "hints.done"
        static let tourOn = "hints.tour"
        static let tourHides = "hints.hides"
        static let betaWarned = "beta.warned"
        static let newBeta = "beta.newest"
        static let betaNoticed = "beta.noticed"
        static let noticeLaunch = "beta.noticeLaunch"
        static let activated = "activate.done"
        static let freeSongs = "free.songs"
        static let freeSeconds = "free.seconds"
        static let signOutPending = "pay.signedOut"
        static let arrived = "arrive.done"
        static let firstLaunchAt = "analytics.firstLaunch"
        static let firstSongSent = "analytics.firstSong"
        static let hintStartSent = "analytics.hintStart"
        static let firstSteps = "analytics.firstSteps"
        static let lastBuild = "analytics.lastBuild"
        static let today = "analytics.day"
    }

    /// The saved settings. A missing or unknown value gives the default.
    public init(from store: some SettingsStore) {
        self.init()
        if let v = store.string(forKey: Key.shuffle).flatMap({ Bool($0) }) { shuffle = v }
        if let v = store.string(forKey: Key.repeatMode).flatMap(RepeatMode.init(rawValue:)) { repeatMode = v }
        if let v = store.string(forKey: Key.songsScope).flatMap(SongsScope.init(rawValue:)) { songsScope = v }
        if let v = classicColor(store) { deviceColor = v }
        // CLA-196 (Jason 01:25 JST 12-04): on when the key is absent. A saved "false" (or any value
        // but "true" or "1") is the kill switch. myPod never writes the key.
        bodyOn = store.string(forKey: Key.bodyOn).map { ["true", "1"].contains($0) } ?? true
        if let v = store.string(forKey: Key.body).flatMap(DeviceBody.init(rawValue:)) { body = v }
        if let v = store.string(forKey: Key.nanoColor).flatMap(DeviceColor.init(rawValue:)) { nanoColor = v }
        if let v = store.string(forKey: Key.clicker).flatMap({ Bool($0) }) { clicker = v }
        if let v = store.string(forKey: Key.lockScreen).flatMap({ Bool($0) }) { lockScreen = v }
        if let v = store.string(forKey: Key.audioQuality).flatMap({ Bool($0) }) { audioQuality = v }
        screenGlass = store.string(forKey: Key.screenGlass).flatMap(ScreenGlass.init(rawValue:))
        darkMode = store.string(forKey: Key.darkMode).flatMap(DarkMode.init(rawValue:)) ?? .auto
        keepScreenOn = store.string(forKey: Key.keepScreenOn) == "true"
        offlineMode = store.string(forKey: Key.offlineMode) == "true"  // CLA-365
        // CLA-360: an unknown or too high value reads as full; a low one as the lowest step.
        brightness = store.string(forKey: Key.brightness).flatMap { Int($0) }.map { $0 > 100 ? 100 : max($0, 0) } ?? 100
        wheelColor = store.string(forKey: Key.wheelColor).flatMap(WheelColor.init(rawValue:)) ?? .black
        phoneBody = PhoneBody(from: store, old: wheelColor)
        haptics = store.string(forKey: Key.haptics).flatMap(HapticsLevel.init(rawValue:)) ?? .light
        if let v = store.string(forKey: Key.coverFlowShows).flatMap(CoverFlowShows.init(rawValue:)) { coverFlowShows = v }
        if let v = store.string(forKey: Key.artistShows).flatMap(ArtistShows.init(rawValue:)) { artistShows = v }
        if let v = store.string(forKey: Key.menuBar).flatMap({ Bool($0) }) { menuBar = v }
        if let v = store.string(forKey: Key.service).flatMap(MusicService.init(rawValue:)) { service = v }
        searchOn = ["true", "1"].contains(store.string(forKey: Key.searchOn))
        if let v = store.string(forKey: Key.setupDone).flatMap({ Bool($0) }) { setupDone = v }
        if setupDone && classicColor(store) == nil { deviceColor = .silver }
        // CLA-196 color rule (Jason 01:22 JST 12-04): one color for the device. Values saved under
        // the old rule (each body kept its own) become the shown body's color.
        if bodyOn { if body == .nano { deviceColor = nanoColor.onClassic } else { nanoColor = deviceColor } }
        if let v = store.string(forKey: Key.hintsDone) {  // the raw values, with commas; unknown ones are dropped
            hintsDone = Set(v.split(separator: ",").compactMap { Hint(rawValue: String($0)) })
        }
        if let v = store.string(forKey: Key.tourOn).flatMap({ Bool($0) }) { tourOn = v }
        if let v = store.string(forKey: Key.tourHides) {  // "tour.play:2,tour.next:1"; unknown ones are dropped
            for pair in v.split(separator: ",") {
                let kv = pair.split(separator: ":")
                if kv.count == 2, let hint = Hint(rawValue: String(kv[0])), let n = Int(kv[1]) { tourHides[hint] = n }
            }
        }
        betaWarned = store.string(forKey: Key.betaWarned).flatMap { Double($0) }
        newBeta = store.string(forKey: Key.newBeta).flatMap { Int($0) }
        betaNoticed = store.string(forKey: Key.betaNoticed).flatMap { Int($0) }
        noticeLaunch = store.string(forKey: Key.noticeLaunch).flatMap { Bool($0) } ?? false  // absent: the beta feed, as before
        activated = store.string(forKey: Key.activated).flatMap { Bool($0) } ?? false
        if let v = store.string(forKey: Key.freeSongs) {  // one ID a line
            let all = v.split(separator: "\n").map(String.init)
            freeSongs = Array(all.prefix(freeSongLimit))
            // Codex on #608: a refund after a full free count adds one "locked." mark past the
            // limit (`lockToPay`), and so does a Sign out ("out."); it must survive a restart, so
            // the rejoin line stays.
            if !freeSongs.contains(where: isRejoinMark), let mark = all.dropFirst(freeSongLimit).first(where: isRejoinMark) {
                freeSongs.append(mark)
            }
        }
        // A bad or negative value counts as no use; at most the limit.
        let seconds = store.string(forKey: Key.freeSeconds).flatMap { Double($0) } ?? 0
        freeSeconds = seconds.isFinite ? min(max(seconds, 0), freeTimeLimit) : 0
        signOutPending = store.string(forKey: Key.signOutPending) == "true"
        arrived = store.string(forKey: Key.arrived).flatMap { Bool($0) } ?? false
        firstLaunchAt = store.string(forKey: Key.firstLaunchAt).flatMap { Double($0) }
        firstSongSent = store.string(forKey: Key.firstSongSent).flatMap { Bool($0) } ?? false
        hintStartSent = store.string(forKey: Key.hintStartSent).flatMap { Bool($0) } ?? false
        if let v = store.string(forKey: Key.firstSteps) {  // as `hintsDone`
            firstSteps = Set(v.split(separator: ",").compactMap { FirstStep(rawValue: String($0)) })
        }
        lastBuild = store.string(forKey: Key.lastBuild).flatMap { Int($0) }
        today = store.string(forKey: Key.today).flatMap { DayUse(saved: $0) }
    }

    /// The saved classic color: Black or Silver only (CLA-196: never a nano color).
    private func classicColor(_ store: some SettingsStore) -> DeviceColor? {
        store.string(forKey: Key.deviceColor).flatMap(DeviceColor.init(rawValue:)).flatMap {
            DeviceBody.classic.colors.contains($0) ? $0 : nil
        }
    }

    public func save(to store: some SettingsStore) {
        store.set(String(shuffle), forKey: Key.shuffle)
        store.set(repeatMode.rawValue, forKey: Key.repeatMode)
        store.set(songsScope.rawValue, forKey: Key.songsScope)
        store.set(deviceColor.rawValue, forKey: Key.deviceColor)
        if bodyOn {  // CLA-196: with the flag off, nothing new is written
            store.set(body.rawValue, forKey: Key.body)
            store.set(nanoColor.rawValue, forKey: Key.nanoColor)
        }
        store.set(String(clicker), forKey: Key.clicker)
        store.set(String(lockScreen), forKey: Key.lockScreen)
        store.set(audioQuality ? nil : "false", forKey: Key.audioQuality)  // CLA-272
        store.set(screenGlass?.rawValue, forKey: Key.screenGlass)  // CLA-227: Blue is saved too
        store.set(darkMode == .auto ? nil : darkMode.rawValue, forKey: Key.darkMode)  // absent = Auto
        store.set(keepScreenOn ? "true" : nil, forKey: Key.keepScreenOn)  // CLA-226
        store.set(offlineMode ? "true" : nil, forKey: Key.offlineMode)  // CLA-365
        store.set(brightness < 100 ? String(brightness) : nil, forKey: Key.brightness)  // CLA-360: absent = full
        store.set(wheelColor == .black ? nil : wheelColor.rawValue, forKey: Key.wheelColor)  // absent = Black
        phoneBody?.save(to: store)
        store.set(haptics == .light ? nil : haptics.rawValue, forKey: Key.haptics)  // absent = Light
        store.set(coverFlowShows.rawValue, forKey: Key.coverFlowShows)
        store.set(artistShows.rawValue, forKey: Key.artistShows)
        store.set(String(menuBar), forKey: Key.menuBar)
        store.set(service.rawValue, forKey: Key.service)
        store.set(String(setupDone), forKey: Key.setupDone)
        store.set(hintsDone.map(\.rawValue).sorted().joined(separator: ","), forKey: Key.hintsDone)
        store.set(String(tourOn), forKey: Key.tourOn)
        store.set(tourHides.map { "\($0.key.rawValue):\($0.value)" }.sorted().joined(separator: ","), forKey: Key.tourHides)
        store.set(betaWarned.map { String($0) }, forKey: Key.betaWarned)
        store.set(newBeta.map { String($0) }, forKey: Key.newBeta)
        store.set(betaNoticed.map { String($0) }, forKey: Key.betaNoticed)
        store.set(noticeLaunch ? "true" : nil, forKey: Key.noticeLaunch)
        store.set(String(activated), forKey: Key.activated)
        store.set(freeSongs.isEmpty ? nil : freeSongs.joined(separator: "\n"), forKey: Key.freeSongs)  // nothing until a song counts
        store.set(freeSeconds > 0 ? String(freeSeconds) : nil, forKey: Key.freeSeconds)
        store.set(signOutPending ? "true" : nil, forKey: Key.signOutPending)
        store.set(String(arrived), forKey: Key.arrived)
        store.set(firstLaunchAt.map { String($0) }, forKey: Key.firstLaunchAt)
        store.set(firstSongSent ? "true" : nil, forKey: Key.firstSongSent)  // only once it went out
        store.set(hintStartSent ? "true" : nil, forKey: Key.hintStartSent)
        store.set(firstSteps.isEmpty ? nil : firstSteps.map(\.rawValue).sorted().joined(separator: ","), forKey: Key.firstSteps)
        store.set(lastBuild.map { String($0) }, forKey: Key.lastBuild)
        store.set(today?.saved, forKey: Key.today)
    }
}

/// CLA-408: the iPhone's body and custom colors in the settings store (Jason "ok" 23:41 JST 12-26).
public struct PhoneBody: Equatable, Sendable {
    public var build = BodyBuild.invisible
    public var custom = CustomBody()

    public init() {}

    init(build: BodyBuild, custom: CustomBody) {
        (self.build, self.custom) = (build, custom)
    }

    /// The saved body. With none of the 4 keys, the old Wheel › Color (`old`) gives it: Custom
    /// with that wheel, or nil for Black. The old key is only read, never changed, so an older
    /// build still shows the person's color.
    init?(from store: some SettingsStore, old: WheelColor) {
        let (build, shell) = (store.string(forKey: Settings.Key.bodyBuild), store.string(forKey: Settings.Key.customShell))
        let (wheel, text) = (store.string(forKey: Settings.Key.customWheel), store.string(forKey: Settings.Key.customText))
        if build == nil && shell == nil && wheel == nil && text == nil {
            guard old != .black else { return nil }
            (self.build, custom) = (.custom, CustomBody(old: old))
            return
        }
        self.build = build.flatMap(BodyBuild.init(rawValue:)) ?? .invisible
        custom = CustomBody(shell: shell.flatMap(BodyShell.init(rawValue:)) ?? .invisible,
                            wheel: wheel.flatMap(BodyColor.init(saved:)) ?? .start,
                            text: text.flatMap(BodyColor.init(saved:)))
    }

    /// The build is always written, "Invisible" too: with no key, the old color would come back.
    func save(to store: some SettingsStore) {
        store.set(build.rawValue, forKey: Settings.Key.bodyBuild)
        store.set(custom.shell == .invisible ? nil : custom.shell.rawValue, forKey: Settings.Key.customShell)
        store.set(custom.wheel == .start ? nil : custom.wheel.saved, forKey: Settings.Key.customWheel)
        store.set(custom.text?.saved, forKey: Settings.Key.customText)
    }
}

extension BodyColor {
    /// "hue,strength,brightness", each number with all its digits, so it reads back the same.
    var saved: String { "\(hue),\(strength),\(brightness)" }

    /// Nil when `saved` is not 3 numbers. A number out of range goes to its limit.
    init?(saved: String) {
        let parts = saved.split(separator: ",", omittingEmptySubsequences: false).map { Double($0) }
        let numbers = parts.compactMap { $0 }.filter(\.isFinite)
        guard parts.count == 3, numbers.count == 3 else { return nil }
        self.init(hue: min(max(numbers[0], 0), 360.0.nextDown), strength: min(max(numbers[1], 0), 100),
                  brightness: min(max(numbers[2], 0), 100))
    }
}

/// Where settings are saved: UserDefaults in the app, a fake in tests. Nothing else is
/// written to disk.
public protocol SettingsStore: AnyObject {
    func string(forKey key: String) -> String?
    func set(_ value: Any?, forKey key: String)
}

extension UserDefaults: SettingsStore {}

extension AppState {
    /// The settings part of the state, which `Store` loads at launch and saves when it changes.
    public var settings: Settings {
        get {
            var v = Settings()
            (v.shuffle, v.repeatMode, v.deviceColor, v.clicker, v.lockScreen) = (shuffle, repeatMode, deviceColor, clicker, lockScreen)
            v.menuBar = menuBar
            v.audioQuality = audioQuality
            v.screenGlass = features.screenGlassChoice ? screenGlass : nil  // CLA-227: the Mac saves nothing
            v.darkMode = darkMode
            v.keepScreenOn = keepScreenOn
            v.offlineMode = offlineSetting
            v.brightness = brightness
            v.wheelColor = features.wheelColor ? wheelColor : .black  // the Mac saves nothing
            v.phoneBody = features.bodyBuild ? PhoneBody(build: bodyBuild, custom: custom) : nil
            v.haptics = features.haptics ? haptics : .light  // the Mac saves nothing
            v.songsScope = songsScope
            v.coverFlowShows = coverFlowShows
            v.artistShows = artistShows
            v.service = service
            v.searchOn = searchOn
            (v.bodyOn, v.body, v.nanoColor) = (bodyOn, body, nanoColor)
            v.setupDone = setupDone
            v.hintsDone = hintsDone
            (v.tourOn, v.tourHides) = (tourOn, tourHides)
            v.betaWarned = betaWarned
            (v.newBeta, v.betaNoticed, v.noticeLaunch) = (newBeta, betaNoticed, noticeLaunch)
            v.activated = activated
            v.freeSongs = freeSongs
            v.freeSeconds = freeSeconds
            v.signOutPending = signOutPending
            v.arrived = arrived
            (v.firstLaunchAt, v.firstSongSent, v.lastBuild, v.today) = (firstLaunchAt, firstSongSent, lastBuild, savedToday)
            v.hintStartSent = hintStartSent
            v.firstSteps = firstStepsSent
            return v
        }
        set {
            (shuffle, repeatMode, deviceColor, clicker, lockScreen) =
                (newValue.shuffle, newValue.repeatMode, newValue.deviceColor, newValue.clicker, newValue.lockScreen)
            menuBar = newValue.menuBar
            audioQuality = newValue.audioQuality
            // CLA-227: the phone shows White until a choice is saved; the Mac is always Blue.
            screenGlass = features.screenGlassChoice ? newValue.screenGlass ?? .white : .blue
            darkMode = platform == .phone ? newValue.darkMode : .auto  // never on the Mac
            keepScreenOn = features.keepScreenOn && newValue.keepScreenOn  // CLA-226: never on the Mac
            offlineSetting = features.offlineMode && newValue.offlineMode  // CLA-365: never on the Mac
            brightness = features.brightness ? newValue.brightness : 100  // CLA-360: the Mac is always full
            wheelColor = features.wheelColor ? newValue.wheelColor : .black  // the Mac's wheel follows its body
            let phoneBody = features.bodyBuild ? newValue.phoneBody ?? PhoneBody() : PhoneBody()  // CLA-408
            (bodyBuild, custom) = (phoneBody.build, phoneBody.custom)
            haptics = features.haptics ? newValue.haptics : .light  // the Mac keeps its Clicker
            songsScope = newValue.songsScope
            coverFlowShows = newValue.coverFlowShows
            artistShows = newValue.artistShows
            service = newValue.service
            searchOn = newValue.searchOn
            // CLA-202: the phone has one body, always black. With `colorChoice` off, `body.on` (on
            // by default) reads as off: no Pick Your myPod, no Body row, no MENU back to it.
            (bodyOn, body, nanoColor) = (newValue.bodyOn && features.colorChoice, newValue.body, newValue.nanoColor)
            setupDone = newValue.setupDone
            hintsDone = newValue.hintsDone
            (tourOn, tourHides) = (newValue.tourOn, newValue.tourHides)
            betaWarned = newValue.betaWarned
            (newBeta, betaNoticed, noticeLaunch) = (newValue.newBeta, newValue.betaNoticed, newValue.noticeLaunch)
            activated = newValue.activated
            freeSongs = newValue.freeSongs
            freeSeconds = newValue.freeSeconds
            signOutPending = newValue.signOutPending
            arrived = newValue.arrived
            (firstLaunchAt, firstSongSent, lastBuild, today) = (newValue.firstLaunchAt, newValue.firstSongSent, newValue.lastBuild, newValue.today)
            hintStartSent = newValue.hintStartSent
            firstStepsSent = newValue.firstSteps
            savedToday = newValue.today
        }
    }
}
