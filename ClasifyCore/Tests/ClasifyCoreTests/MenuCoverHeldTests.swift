import Testing
@testable import ClasifyCore

/// The main menu's covers when MENU goes back to it from Songs. The skin draws the grey note square
/// while no cover of the menu's set is in memory (`MainArt`), and the phone's loader holds and loads
/// only the covers in use (`AppState.coversInUse`). So one cover at least of the set that the menu
/// opens with must be in use before the press.
@Suite struct MenuCoverHeldTests {
    static func track(_ i: Int) -> Track {
        Track(id: "applemusic:song:\(i)", title: "Song \(i)", artist: "Artist \(i)", duration: 200, coverID: "small\(i)",
              album: Album(id: "applemusic:album:l.\(i)", name: "Album \(i)", artist: "Artist \(i)"), largeCoverID: "large\(i)")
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
        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true; s.service = .appleMusic; s.words = .appleMusic
        let songs = (0..<albums).map(track)
        s.library = [Playlist(id: Playlist.likedSongsID, name: "Songs", tracks: songs), Playlist(id: Playlist.libraryID, name: "Library", tracks: songs)]
        s.loadedTracks = [Playlist.likedSongsID, Playlist.libraryID]
        s.stack = [Frame(screen: .main)]
        s.refreshArt()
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
}
