import Testing
@testable import ClasifyCore

/// CLA-315 (Jason 01:11 JST 12-15: "main menu cover quickly spinning over a few different albums
/// on the first load"): the main menu's covers come from `artPool`, which grows as the library,
/// the All list and each playlist are read. Each read ran `refreshArt`, and a bigger pool gave a
/// new set of 8, so the panel faded to new covers several times in the first seconds.
@Suite struct MainArtKeepTests {
    /// The main menu on Apple Music with 12 library albums, a full set of 8 showing.
    func appleMenu() -> AppState {
        var s = mainMenu()
        s.service = .appleMusic; s.words = .appleMusic
        let songs = (0..<12).map { i in
            Track(id: "t\(i)", title: "t\(i)", artist: "a", duration: 100, coverID: "c\(i)",
                  album: Album(id: "applemusic:album:\(i)", name: "Album \(i)"))
        }
        s.library = [Playlist(id: s.albumsList, name: "", tracks: songs)]
        s.loadedTracks = [s.albumsList]
        s.songsScope = .libraryOnly
        s.artRow = s.mainRow
        s.artSeed = 12345
        s.refreshArt()
        return s
    }

    /// 20 playlists with their own pictures, as their reads come in after the first set shows.
    func playlists() -> [Playlist] {
        (0..<20).map { i in
            Playlist(id: "applemusic:playlist:\(i)", name: "P\(i)", tracks: [], trackCount: 1, coverID: "p\(i)")
        }
    }

    func covers(_ art: [Track]) -> [String] { art.compactMap(\.coverID) }

    /// The set that shows stays while the pool grows: the playlists join at the next set.
    @Test func aShownSetStaysWhileThePoolGrows() {
        var s = appleMenu()
        let shown = covers(s.mainArt)
        #expect(shown.count == mainArtCount)
        s.library += playlists()
        // The fault is real for this seed: a new cover sorts before one that shows, so a pick
        // from the grown pool is another set.
        let worst = shown.map { AppState.mix(s.artSeed, $0) }.max() ?? 0
        #expect((0..<20).contains { AppState.mix(s.artSeed, "p\($0)") < worst })
        #expect(covers(AppState.albums(s.artPool, seed: s.artSeed, count: mainArtCount)) != shown)
        s.refreshArt()
        #expect(covers(s.mainArt) == shown)
    }
}
