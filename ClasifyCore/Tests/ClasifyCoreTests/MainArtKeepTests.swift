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
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aShownSetStaysWhileThePoolGrows") }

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

    /// A new seed (the menu opens again, or the next loop) picks from the whole pool.
    @Test func aNewSeedPicksFromTheGrownPool() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aNewSeedPicksFromTheGrownPool") }

        var s = appleMenu()
        s.library += playlists()
        s.artSeed = 777
        s.refreshArt()
        #expect(covers(s.mainArt) == covers(AppState.albums(s.artPool, seed: 777, count: mainArtCount)))
        #expect(s.artPicked == 777)
    }

    /// The menu opens: the reducer forgets the picked seed, so the set is picked again.
    @Test func openingTheMenuForgetsThePick() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) openingTheMenuForgetsThePick") }

        var s = appleMenu()
        s.stack.append(Frame(screen: .settings))
        s.library += playlists()
        _ = reduceDeep(&s, .menu, Dependencies(now: { 1000 }, random: { _ in 12345 }))
        #expect(s.top.screen == .main && s.artSeed == 12345)
        #expect(covers(s.mainArt) == covers(AppState.albums(s.artPool, seed: 12345, count: mainArtCount)))
    }

    /// A playlist row's covers are not a picked set: back on a default row, the set is picked again.
    @Test func anotherRowsCoversAreNotKept() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anotherRowsCoversAreNotKept") }

        var s = appleMenu()
        s.library += [Playlist(id: "applemusic:playlist:x", name: "X", tracks: (0..<8).map { i in
            Track(id: "x\(i)", title: "x", artist: "a", duration: 100, coverID: "c\(i)")
        })]
        s.loadedTracks.insert("applemusic:playlist:x")
        s.artRow = .playlist("applemusic:playlist:x")
        s.refreshArt()
        #expect(s.artPicked == nil)
        s.artRow = s.mainRow
        s.refreshArt()
        #expect(s.artPicked == s.artSeed)
        #expect(covers(s.mainArt) == covers(AppState.albums(s.artPool, seed: s.artSeed, count: mainArtCount)))
    }

    /// A set with fewer than 8 covers still changes when more load.
    @Test func aSmallSetStillGrows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSmallSetStillGrows") }

        var s = appleMenu()
        s.library[0].tracks = Array(s.library[0].tracks.prefix(3))
        s.refreshArt()
        #expect(s.mainArt.count == 3)
        s.library += playlists()
        s.refreshArt()
        #expect(s.mainArt.count == mainArtCount)
    }

    /// The set that the next loop takes stays too.
    @Test func theNextLoopsSetIsKept() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theNextLoopsSetIsKept") }

        var s = appleMenu()
        s.library += playlists()
        s.nextArtSeed = 99
        s.nextArt = AppState.artSet(s.artPool, skip: Set(covers(s.mainArt)), avoid: s.mainArt.last?.coverID, seed: 99, count: mainArtCount)
        s.renewArt()
        let shown = covers(s.mainArt)
        #expect(s.artPicked == 99 && shown.count == mainArtCount)
        s.library += [Playlist(id: "applemusic:playlist:late", name: "Late", tracks: [], trackCount: 1, coverID: "late")]
        s.refreshArt()
        #expect(covers(s.mainArt) == shown)
    }

    /// Codex on #869: the next set, picked before the pool grew, is picked again from the whole
    /// pool, so the covers that loaded late can come in the next loop.
    @Test func theNextSetIsPickedAgainWhenThePoolGrows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theNextSetIsPickedAgainWhenThePoolGrows") }

        var s = appleMenu()
        s.armArtLoop(now: 1000, restarted: true, seed: { 4242 })
        #expect(s.nextArtPool == 12 && s.nextArt.count == mainArtCount)
        s.library += playlists()
        s.refreshArt()
        s.armArtLoop(now: 1001, restarted: false, seed: { 1 })
        #expect(s.nextArtSeed == 4242 && s.nextArtPool == s.artPool.count)
        let expected = AppState.artSet(
            s.artPool, skip: Set(covers(s.mainArt)), avoid: s.mainArt.last?.coverID, seed: 4242, count: mainArtCount)
        #expect(covers(s.nextArt) == covers(expected))
        #expect(covers(s.nextArt).contains { $0.hasPrefix("p") })
    }

    /// Codex on #869: a reread that replaces a cover but keeps the pool's size also picks the
    /// next set again, so a removed cover does not come back.
    @Test func theNextSetIsPickedAgainWhenACoverIsReplaced() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theNextSetIsPickedAgainWhenACoverIsReplaced") }

        var s = appleMenu()
        s.library += playlists()
        s.refreshArt()
        s.armArtLoop(now: 1000, restarted: true, seed: { 4242 })
        let count = s.artPool.count
        guard let gone = covers(s.nextArt).first(where: { $0.hasPrefix("p") }),
              let i = s.library.firstIndex(where: { $0.coverID == gone }) else {
            Issue.record("the next set should have a playlist cover"); return
        }
        s.library[i].coverID = "new"
        s.refreshArt()
        s.armArtLoop(now: 1001, restarted: false, seed: { 1 })
        #expect(s.artPool.count == count && s.nextArtSeed == 4242)
        #expect(!covers(s.nextArt).contains(gone))
    }
}
