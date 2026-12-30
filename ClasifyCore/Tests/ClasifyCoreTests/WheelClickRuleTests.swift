import Testing
@testable import ClasifyCore

/// #1491 (Jason 16:15 JST 12-29): while the wheel can still scroll, each step moves and clicks once.
/// At the first and the last item a further step moves nothing and is silent. Here: every screen
/// that the wheel turns, from one end to the other and back, on the iPhone and on the Mac.
/// The big letter's own steps are in `CoverFlowTests` and `LetterListsTests`.
@MainActor @Suite struct WheelClickRuleTests {
    /// What the wheel does on each screen. No default: a new screen must get its place here.
    enum Kind { case turns, still }
    static func kind(_ screen: Screen) -> Kind {
        switch screen {
        case .login, .auth, .main, .playlists, .albums, .tracks, .settings, .confirm, .about, .now, .coverFlow, .albumPanel, .color,
            .spotifyApp, .pickBody, .loginFailed, .premium, .pickMusic, .accessOff, .licenses, .license, .artists, .artistAlbums,
            .betaSoon, .betaEnded, .betaNew, .activate, .activation, .noSongs, .search, .brightness, .settingsGroup, .bodies,
            .customBody, .bodyColor: .turns
        case .hello, .yourMusic, .loggedIn, .pay, .nowLoading: .still
        }
    }
    static let screens: [Screen] = [
        .login, .auth, .main, .playlists, .albums, .tracks(playlist: "applemusic:playlist:p"), .tracks(playlist: Playlist.songsID),
        .settings, .confirm, .about, .now, .coverFlow, .albumPanel(album: "applemusic:album:p"), .color, .spotifyApp, .pickBody,
        .loginFailed, .premium, .pickMusic, .accessOff, .licenses, .license(0), .artists, .artistAlbums(artist: ArtistAlbumsTests.joni),
        .betaSoon, .betaEnded, .betaNew, .activate, .activation, .noSongs, .search, .brightness, .settingsGroup(.music),
        .settingsGroup(.screen), .settingsGroup(.wheel), .bodies, .customBody,
    ]
    /// The screens with one row or none on this platform: every step there is silent.
    static func short(_ platform: Platform) -> [Screen] {
        [.login, .spotifyApp, .activate, .activation]
            + (platform == .phone ? [.pickMusic, .accessOff] : [.settingsGroup(.screen), .settingsGroup(.wheel)])
    }

    @MainActor final class Rig {
        final class Clock: @unchecked Sendable { var now = 200.0 }  // safe: only the main actor uses it here
        let clock = Clock(), store: Store
        var clicks = 0
        private var degrees = 0.0

        init(_ screen: Screen, _ platform: Platform, set: (inout AppState) -> Void = { _ in }) {
            var s = LetterListsTests().state(screen, platform: platform)
            for i in s.library.indices where s.library[i].id == "applemusic:playlist:p" {  // one album, 30 songs
                let album = Album(id: "applemusic:album:p", name: "P", artist: "P")
                s.library[i].tracks = (0..<30).map { Track(id: "p\($0)", title: "P\($0)", artist: "P", duration: 100, album: album) }
                s.library.append(Playlist(id: album.id, name: "P", tracks: s.library[i].tracks))
                s.loadedTracks.insert(album.id); s.readAt[album.id] = 100
            }
            s.current = TrackRef(playlist: "applemusic:playlist:p", track: "p0")
            if case .artistAlbums = screen { s = ArtistAlbumsOpenTests().onAlbums(); s.platform = platform }
            if screen == .search { s.searchQuery = "p"; s.searchResults = Search.results("p", in: s); s.searchPicked = true }
            s.aboutIdleAt = 200  // Cappy is awake
            set(&s)
            let clock = clock, library = FakeLibrary()
            library.words = .appleMusic
            store = Store(player: FakePlayer(), library: library, state: s,
                          env: Dependencies(now: { clock.now }, random: { _ in 0 }), platform: platform)
            store.onWheelStep = { [unowned self] in clicks += 1 }
            if store.state.wheelFollows { store.send(.wheelFollow(turned: 0)) }
        }
        /// All that a wheel step can move on a screen, read here and not through `wheelMoved`.
        var place: String {
            let s = store.state
            return "\(s.top.sel) \(s.top.off) \(s.volume) \(s.t) \(s.shuffle) \(s.repeatMode) \(s.brightness) \(s.custom) \(s.searchPicked)"
        }
        /// One step: "c" moved with one click, "-" neither, else what went wrong.
        func step(_ d: Int, gap: Double) -> String {
            clock.now += gap
            let before = place, count = clicks
            if store.state.wheelFollows {
                degrees += 24 * Double(d)
                store.send(.wheelFollow(turned: degrees))
            } else {
                store.send(.wheel(d))
            }
            switch (place != before, clicks - count) {
            case (true, 1): return "c"
            case (false, 0): return "-"
            case let (moved, clicks): return "(moved \(moved), clicks \(clicks))"
            }
        }
        func steps(_ count: Int, _ d: Int, gap: Double = 0.3) -> String { (0..<count).map { _ in step(d, gap: gap) }.joined() }
        /// Steps until five in a row are silent (200 at most).
        func turn(_ d: Int, gap: Double = 0.3) -> String {
            var line = ""
            while !line.hasSuffix("-----") && line.count < 200 { line += step(d, gap: gap) }
            return line
        }
    }

    /// From an end to the other: clicks, then only silence.
    static func toTheEnd(_ line: String) -> Bool { line.wholeMatch(of: /c+-----/) != nil }

    @Test func theListOfScreensIsWhole() {
        #expect(Self.screens.allSatisfy { Self.kind($0) == .turns })
    }

    @Test func eachStepClicksUntilTheEndAndThenNone() async {
        for platform in [Platform.phone, .mac] {
            for screen in Self.screens {
                await Task.yield()  // the timed tests share the main actor
                let r = Rig(screen, platform)
                _ = r.turn(-1)  // to the first item
                #expect(r.steps(5, -1) == "-----", "\(platform) \(screen): at the start")
                let on = r.turn(1), atEnd = r.store.state.top, back = r.turn(-1)
                if Self.short(platform).contains(screen) {
                    #expect(!on.contains("c") && !on.contains("("), "\(platform) \(screen) \(on)")
                    continue
                }
                #expect(Self.toTheEnd(on), "\(platform) \(screen) on: \(on)")
                #expect(Self.toTheEnd(back), "\(platform) \(screen) back: \(back)")
                let rows = r.store.state.rows(for: atEnd).count
                if screen.isList || screen == .coverFlow { #expect(atEnd.sel == rows - 1, "\(platform) \(screen): the last item") }
            }
        }
    }

    /// A fast turn moves more rows a step, still one click each, and ends on the last item.
    @Test func aFastTurnClicksUntilTheEndToo() {
        for platform in [Platform.phone, .mac] {
            for screen in [Screen.tracks(playlist: "applemusic:playlist:p"), .albumPanel(album: "applemusic:album:p"), .playlists,
                           .settings, .licenses, .license(0), .about, .search] {
                let r = Rig(screen, platform)
                let on = r.turn(1, gap: 0.03), back = r.turn(-1, gap: 0.03)
                #expect(Self.toTheEnd(on) && Self.toTheEnd(back), "\(platform) \(screen) \(on) \(back)")
            }
        }
    }

    /// The iPhone's color screen: Strength and Brightness have two ends, and so has the row of ready
    /// colors (CLA-448, `eachStepClicksUntilTheEndAndThenNone`). The color bar is a ring: it has none.
    @Test func theColorBarsClickUntilTheirEnds() {
        for part in [BodyColorPart.wheel, .text] {
            for bar in BodyColorBar.allCases {
                let r = Rig(.bodyColor(part), .phone) { $0.top.sel = bar.rawValue + (part == .wheel ? 1 : 0) }
                _ = r.turn(-1)
                let on = r.turn(1), back = r.turn(-1)
                if bar == .color {
                    #expect(!(on + back).contains { $0 != "c" }, "\(part) \(on) \(back)")
                } else {
                    #expect(Self.toTheEnd(on) && Self.toTheEnd(back), "\(part) \(bar) \(on) \(back)")
                }
            }
        }
    }

    /// Two steps that change the picture and do not scroll are silent today. On the Mac a turn
    /// wakes the sleeping Cappy in About (change 210); on Search the first turn picks the first row
    /// (CLA-183). This test says what is built, for the review of the rule.
    @Test func theWakeOfCappyAndTheFirstPickOnSearchAreSilent() {
        let about = Rig(.about, .mac) { $0.aboutIdleAt = 0 }
        #expect(about.store.state.aboutPose(at: 200).pose == .sleep && about.steps(2, 1) == "-c")
        let search = Rig(.search, .mac) { $0.searchPicked = false }
        #expect(search.steps(1, 1) == "(moved true, clicks 0)" && search.steps(1, 1) == "c")
    }

    /// Now Playing's bars: volume, the place in the song, Shuffle and Repeat.
    @Test func nowPlayingsBarsClickUntilTheirEnds() {
        for platform in [Platform.phone, .mac] {
            for mode in [NowMode.volume, .scrub, .shuffle, .repeatMode] {
                let r = Rig(.now, platform) { $0.nowMode = mode }
                _ = r.turn(-1, gap: 0.05)
                let on = r.turn(1, gap: 0.05), back = r.turn(-1, gap: 0.05)
                #expect(r.store.state.nowMode == mode && Self.toTheEnd(on) && Self.toTheEnd(back), "\(platform) \(mode) \(on) \(back)")
            }
        }
    }
}
