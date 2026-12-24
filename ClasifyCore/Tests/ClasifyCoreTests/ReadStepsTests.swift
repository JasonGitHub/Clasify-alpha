import Foundation
import Testing
@testable import ClasifyCore

/// Read steps (log only, plan builder2/reads-off-main PR 0): one line per read with each
/// main-thread step named and timed. Fixed words, counts and ms only.
@Test func theReadStepsLineNamesEachStepAndTheLongest() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theReadStepsLineNamesEachStepAndTheLongest") }

    var steps = ReadSteps("all songs", songs: 0)
    steps.add("merge", ms: 9.04)
    steps.add("order", ms: 20)
    steps.add("order", ms: 5)  // a second part of the same step adds to it
    steps.songs = 775
    #expect(steps.line == "read steps: all songs, 775 songs: merge 9.0, order 25.0 (main 34.0 ms, longest order 25.0 ms)")
    #expect(ReadSteps("tracks", songs: 1).line == "read steps: tracks, 1 song: - (main 0.0 ms)")
}

@Test func theStoreTimesOnlyTheReadResults() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStoreTimesOnlyTheReadResults") }

    #expect(ListBuilds.isReadResult(.tracksRefreshed(playlist: "p", tracks: [])))
    #expect(ListBuilds.isReadResult(.artTracksRead(token: 1, playlist: "p", tracks: nil)))
    #expect(ListBuilds.isReadResult(.playlistsLoaded(token: 1, playlists: nil)))
    #expect(!ListBuilds.isReadResult(.select))
    #expect(!ListBuilds.isReadResult(.tick))
}

/// The baseline for plan builder2/reads-off-main (PR 0): a made library of `songs` songs in
/// `albums` albums, with accents, "The " and numbers in the names, as the app reads it. It runs
/// the pure steps that the app runs on the main thread and prints their ms (Linux or Mac CI, not
/// the phone: a baseline to compare, not a gate). The gates of PR 1-4 are work counts.
enum MadeLibrary {
    static let words = ["Été", "The Blue", "1989", "Ångström", "the end", "Zoë", "Aja", "Mañana", "Gold", "#1 Hits"]

    static func tracks(songs: Int, albums: Int, prefix: String = "t") -> [Track] {
        (0..<songs).map { i in
            let a = i % albums
            return Track(id: "\(prefix)\(i)", title: "\(words[i % words.count]) song \(i * 7919 % songs)", artist: "artist \(a % 97)",
                         duration: 200, album: Album(id: "applemusic:album:\(a)", name: "\(words[a % words.count]) album \(a)"))
        }
    }
}

@Suite struct ReadBenchTests {
    static func ms(_ work: () -> Void) -> Double {
        let start = ContinuousClock.now
        work()
        return ReadSteps.ms(ContinuousClock.now - start)
    }

    func bench(songs: Int, albums: Int) -> String {
        let library = MadeLibrary.tracks(songs: songs, albums: albums)
        let playlists = (0..<40).map { p in Array(library[(p * 37 % songs)...].prefix(songs / 40)) + MadeLibrary.tracks(songs: 25, albums: 5, prefix: "p\(p)-") }
        var merged: [Track] = []
        let merge = Self.ms { merged = MergedSongs.merge(library: library, playlists: playlists, id: \.id) }
        var ordered: [Track] = []
        let order = Self.ms { ordered = Track.titleOrder(merged) }
        var s = mainMenu()
        s.library = [Playlist(id: Playlist.likedSongsID, name: "Liked Songs", tracks: ordered)]
        s.loadedTracks = [Playlist.likedSongsID]
        s.readAt[Playlist.likedSongsID] = 100
        let lists = Self.ms { _ = s.albums; _ = s.coverFlowAlbums }
        s.refreshing = [Playlist.likedSongsID]
        let apply = Self.ms { _ = send(&s, .tracksRefreshed(playlist: Playlist.likedSongsID, tracks: ordered.reversed()), now: 200) }
        let after = Self.ms { _ = s.albums; _ = s.coverFlowAlbums }
        #expect(s.library[0].tracks.count == ordered.count)
        return "\(songs) songs: merge \(ReadSteps.text(merge)), order \(ReadSteps.text(order)), lists \(ReadSteps.text(lists)), "
            + "apply \(ReadSteps.text(apply)), lists after apply \(ReadSteps.text(after)) ms (\(merged.count) merged)"
    }

    @Test func theBaselineAt775And10000Songs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theBaselineAt775And10000Songs") }

        print("read bench: " + bench(songs: 775, albums: 60))
        print("read bench: " + bench(songs: 10_000, albums: 900))
    }
}

/// Codex on set #1083: a list built inside another list's build (Cover Flow reads the albums on a
/// cold cache) is a child span of it, so its time is not named twice.
@MainActor @Test func aListBuiltInsideAnotherIsItsChildSpan() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aListBuiltInsideAnotherIsItsChildSpan") }

    let work = MainWork()
    // A fixed clock (CI's sleeps are not exact): outer opens at 0, inner 1 to 4 ms, outer closes at 5 ms.
    let times = [0.0, 0.001, 0.004, 0.005]
    var calls = 0
    work.clock = { calls += 1; return times[min(calls, times.count) - 1] }
    work.set(on: true)
    calls = 0  // `set(on:)` reads the clock too
    let log = PlayLog()
    log.start()
    let made = ListBuilds.time("cover flow", log: log, work: work, onMain: true) {
        ListBuilds.time("albums", log: log, work: work, onMain: true) { 7 }
    }
    #expect(made == 7)
    let outer = work.spans.firstIndex { $0.kind == "lists:cover flow" }
    let inner = work.spans.firstIndex { $0.kind == "lists:albums" }
    #expect(outer != nil && inner != nil)
    #expect(work.spans[outer ?? 0].parent == nil && work.spans[inner ?? 0].parent == outer)
    // Own times: inner 3 ms, outer 5 - 3 = 2 ms; the named time is 5 ms, not 8 (counted once).
    #expect(work.note(from: 0, to: 0.005, top: 2) == "(lists:albums 3.0 ms, lists:cover flow 2.0 ms, other 0.0 ms)")
}
