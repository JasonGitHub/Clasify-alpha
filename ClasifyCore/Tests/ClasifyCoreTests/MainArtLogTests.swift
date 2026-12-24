import Testing
@testable import ClasifyCore

/// CLA-334 (log only; Jason 13:56 JST 12-15: "I think I'm still seeing some album cover too
/// often on open, can you log some stats?"): the play log lines about the main menu's cover
/// sets. Counts and pool positions only, no names or IDs.
@Suite struct MainArtLogTests {
    /// The main menu on Apple Music with 12 library albums and 3 playlists with their own
    /// pictures (Cover Flow shows playlists), no set picked yet.
    func appleMenu() -> AppState {
        var s = mainMenu()
        s.service = .appleMusic; s.words = .appleMusic
        let songs = (0..<12).map { i in
            Track(id: "t\(i)", title: "t\(i)", artist: "a", duration: 100, coverID: "c\(i)",
                  album: Album(id: "applemusic:album:\(i)", name: "Album \(i)"))
        }
        s.library = [Playlist(id: s.albumsList, name: "", tracks: songs)]
            + (0..<3).map { Playlist(id: "applemusic:playlist:\($0)", name: "P\($0)", tracks: [], trackCount: 1, coverID: "p\($0)") }
        s.loadedTracks = [s.albumsList]
        s.songsScope = .libraryOnly
        s.coverFlowShows = .all
        s.artRow = s.mainRow
        s.mainArt = []
        s.artPicked = nil
        return s
    }

    @Test func theOpenLineSaysWhenAndFromWhatPool() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theOpenLineSaysWhenAndFromWhatPool") }

        #expect(MainArtLog.openLine(seconds: 3.42, parts: .init(library: 380, outside: 20, playlists: 12), remembered: 2.91)
            == "main art: first set 3.4 s after launch, pool 412 (library 380, outside 20, playlists 12), remembered set shown 2.9 s")
        #expect(MainArtLog.openLine(seconds: 0.5, parts: .init(library: 9, outside: 0, playlists: 0), remembered: nil)
            == "main art: first set 0.5 s after launch, pool 9 (library 9, outside 0, playlists 0), no remembered set")
    }

    @Test func theSetLineGivesPoolPositionsFromOne() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSetLineGivesPoolPositionsFromOne") }

        #expect(MainArtLog.setLine(number: 2, positions: [17, 203, nil, 1], pool: 412)
            == "main art: set 2, pool positions 17 203 - 1 of 412")
    }

    /// Launch with remembered covers, then the first set from the pool: both lines, once.
    @Test func theFirstSetWritesBothLines() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFirstSetWritesBothLines") }

        var log = MainArtLog()
        var s = appleMenu()
        #expect(log.lines(from: s, to: s, now: 100).isEmpty)  // the launch: the clock starts
        var remembered = s
        remembered.rememberedArt = [RememberedCover(coverID: "c1"), RememberedCover(coverID: "c2")]
        remembered.mainArt = remembered.rememberedArt.map(\.track)
        #expect(log.lines(from: s, to: remembered, now: 100.5).isEmpty)
        s = remembered
        var picked = s
        picked.artSeed = 12345
        picked.refreshArt()
        #expect(picked.artPicked == 12345 && picked.mainArt.count == mainArtCount)
        let pool = picked.artPool.compactMap(\.coverID)
        let positions = picked.mainArt.map { t in pool.firstIndex(of: t.coverID ?? "").map { $0 + 1 } }
        #expect(log.lines(from: s, to: picked, now: 103.42) == [
            "main art: first set 3.4 s after launch, pool 15 (library 12, outside 0, playlists 3), remembered set shown 2.9 s",
            MainArtLog.setLine(number: 1, positions: positions, pool: 15),
        ])
        // The same set again (a row with its own covers, then back): no line.
        var other = picked
        other.artPicked = nil
        #expect(log.lines(from: picked, to: other, now: 104).isEmpty)
        #expect(log.lines(from: other, to: picked, now: 105).isEmpty)
        // The next loop's set: one set line.
        var next = picked
        next.nextArt = AppState.artSet(picked.artPool, skip: Set(pool.filter { c in picked.mainArt.contains { $0.coverID == c } }),
                                       avoid: picked.mainArt.last?.coverID, seed: 99, count: mainArtCount)
        next.nextArtSeed = 99
        next.renewArt()
        let lines = log.lines(from: picked, to: next, now: 160)
        #expect(lines.count == 1 && lines[0].hasPrefix("main art: set 2, pool positions ") && lines[0].hasSuffix(" of 15"))
    }

    /// Covers that are not from the pool (Now Playing's cover, a playlist row's) write nothing.
    @Test func aSetNotFromThePoolWritesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSetNotFromThePoolWritesNothing") }

        var log = MainArtLog()
        let s = appleMenu()
        _ = log.lines(from: s, to: s, now: 0)
        var row = s
        row.mainArt = [Track(id: "x", title: "x", artist: "a", duration: 1, coverID: "c0")]
        #expect(log.lines(from: s, to: row, now: 1).isEmpty)
    }
}
