import Testing
import ClasifyCore

/// The main menu's covers when MENU goes back to it from Songs. The skin draws the grey note square
/// while no cover of the menu's set is in memory (`MainArt`), and the phone's loader holds and loads
/// only the covers in use (`AppState.coversInUse`). So one cover at least of the set that the menu
/// opens with must be in use before the press.
@Suite struct MenuCoverHeldTests {
    static func track(_ i: Int) -> Track {
        Track(id: "applemusic:song:\(i)", title: "Song \(i)", artist: "Artist \(i)", duration: 200, coverID: "small\(i)",
              album: Album(id: "applemusic:album:l.\(i)", name: "Album \(i)", artist: "Artist \(i)"), largeCoverID: "large\(i)")
    }

    static func state(albums: Int, platform: Platform = .phone) -> AppState {
        var s = AppState(platform: platform)
        s.setupDone = true; s.signedIn = true; s.service = .appleMusic; s.words = .appleMusic
        let songs = (0..<albums).map(track)
        s.library = [Playlist(id: Playlist.likedSongsID, name: "Songs", tracks: songs), Playlist(id: Playlist.libraryID, name: "Library", tracks: songs)]
        s.loadedTracks = [Playlist.likedSongsID, Playlist.libraryID]
        s.stack = [Frame(screen: .main)]
        s.refreshArt()
        return s
    }

    /// The phone's main menu with `albums` albums, and each random number a new one, as in the app.
    static func run(albums: Int, rest: Double) -> (onMenu: Set<String>, inSongs: Set<String>, opens: Set<String>, screens: [Screen]) {
        var seed = 0, now = 1000.0
        func act(_ s: inout AppState, _ action: Action) {
            let at = now, n0 = seed
            let env = Dependencies(now: { at }, random: { n in (n0 &* 7_919_317 &+ 104_729) % n })
            _ = reduce(&s, action, env)
            seed += 1
        }
        func wait(_ s: inout AppState, _ time: Double) {
            let end = now + time
            while now < end { now += 0.25; act(&s, .tick) }
        }
        var s = state(albums: albums)
        wait(&s, 1)
        let large = { (s: AppState) in Set(s.coversInUse(large: true, now: now).filter { $0.hasPrefix("large") }) }
        let onMenu = large(s)
        s.top.sel = s.rows(for: s.top).firstIndex { $0 == .songs } ?? 0
        act(&s, .select)
        var screens = [s.top.screen]
        wait(&s, rest)
        let inSongs = large(s)
        act(&s, .menu)
        screens.append(s.top.screen)
        return (onMenu, inSongs, Set(s.mainArt.compactMap(\.largeCoverID)), screens)
    }

    @Test(arguments: [40, 1_000], [0.25, 1, 10]) func theMenuOpensWithACoverThatWasInUse(albums: Int, rest: Double) {
        let r = Self.run(albums: albums, rest: rest)
        print("menu covers: \(albums) albums, \(rest) s in \(r.screens[0]): on the menu before \(r.onMenu.count) in use, in Songs \(r.inSongs.count), "
              + "the menu opens with \(r.opens.count), of them in use in Songs \(r.opens.intersection(r.inSongs).count), on the menu before \(r.opens.intersection(r.onMenu).count)")
        #expect(r.screens[0] != .main && r.screens[1] == .main && !r.opens.isEmpty)  // Songs opened, and MENU went back
        #expect(!r.opens.isDisjoint(with: r.inSongs), "no cover of the menu's set was in use before MENU")
    }

    /// The menu's covers after a visit to each kind of screen, and the memory that waits for it.
    @Test func onlyTheFirstCoverWaitsAndTheMenuTakesTheWholeSet() {
        var s = Self.state(albums: 1_000)
        let env = Dependencies(now: { 1001 }, random: { n in 424_243 % n })
        s.top.sel = s.rows(for: s.top).firstIndex { $0 == .songs } ?? 0
        let before = s.mainArt.map(\.coverID)
        _ = reduce(&s, .select, env)
        let waits = s.menuArt
        #expect(waits.count == mainArtCount && s.coversInUse(large: true, now: 1001) == [waits[0].coverID!, waits[0].largeCoverID!])
        _ = reduce(&s, .menu, env)
        #expect(s.mainArt == waits && s.menuArt.isEmpty)
        #expect((s.mainArt.map(\.coverID) == before) == false)
        // The covers that wait left the library: the menu picks others.
        _ = reduce(&s, .select, env)
        let gone = Set(s.menuArt.map(\.id))
        for i in s.library.indices { s.library[i].tracks.removeAll { gone.contains($0.id) } }
        _ = reduce(&s, .menu, env)
        #expect(!s.mainArt.isEmpty && gone.isDisjoint(with: s.mainArt.map(\.id)))
    }

    /// The Mac draws the small cover at once and keeps its own way: no cover waits.
    @Test func theMacHoldsNoCoverForTheMenu() {
        var s = Self.state(albums: 1_000, platform: .mac)
        let env = Dependencies(now: { 1001 }, random: { n in 424_243 % n })
        s.top.sel = s.rows(for: s.top).firstIndex { $0 == .settings } ?? 0
        _ = reduce(&s, .select, env)
        #expect(s.top.screen != .main && s.menuArt.isEmpty)
    }

    /// Codex on #1559: the Playlists row has its own covers, so the set that waits comes from them.
    @Test func thePlaylistsRowWaitsWithItsOwnCovers() {
        var s = Self.state(albums: 1_000)
        let own = (0..<20).map { i in
            Track(id: "applemusic:song:p\(i)", title: "P \(i)", artist: "Artist", duration: 200, coverID: "psmall\(i)",
                  album: Album(id: "applemusic:album:l.p\(i)", name: "Album p\(i)", artist: "Artist"), largeCoverID: "plarge\(i)")
        }
        s.library.append(Playlist(id: "applemusic:playlist:p", name: "Mix", tracks: own))
        s.loadedTracks.insert("applemusic:playlist:p")
        var now = 1001.0
        func act(_ action: Action) { let at = now; _ = reduce(&s, action, Dependencies(now: { at }, random: { n in 424_243 % n })) }
        s.top.sel = s.rows(for: s.top).firstIndex { $0 == .playlists } ?? 0
        for _ in 0..<20 { now += 0.25; act(.tick) }
        s.artRow = .playlists
        s.refreshArt()
        #expect(!s.mainArt.isEmpty && s.mainArt.allSatisfy { $0.coverID?.hasPrefix("psmall") == true })
        act(.select)
        #expect(s.top.screen == .playlists)
        let waits = s.menuArt
        #expect(!waits.isEmpty && waits.allSatisfy { $0.coverID?.hasPrefix("psmall") == true })
        act(.menu)
        #expect(s.top.screen == .main && s.mainArt == waits)
    }

    /// Codex on #1560: a playlist that loads while the menu is closed gives more covers than the few
    /// that waited. The menu opens with the first one that waited, and a full set.
    @Test func aSmallSetThatWaitedGrowsWithItsPool() {
        var s = Self.state(albums: 1)
        let one = s.library[0].tracks
        let more = one + (1..<3).map(Self.track)
        s.library.append(Playlist(id: "applemusic:playlist:p", name: "Mix", tracks: one))
        s.loadedTracks.insert("applemusic:playlist:p")
        let env = Dependencies(now: { 1001 }, random: { n in 424_243 % n })
        s.top.sel = s.rows(for: s.top).firstIndex { $0 == .playlists } ?? 0
        s.artRow = .playlists
        s.refreshArt()
        _ = reduce(&s, .select, env)
        #expect(s.menuArt.map(\.coverID) == ["small0"])
        s.library[s.library.count - 1].tracks = more
        _ = reduce(&s, .menu, env)
        #expect(s.mainArt.first?.coverID == "small0")
        #expect(Set(s.mainArt.map(\.coverID)) == ["small0", "small1", "small2"])
    }
}
