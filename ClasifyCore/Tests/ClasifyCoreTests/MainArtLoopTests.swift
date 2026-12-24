import Foundation
import Testing
@testable import ClasifyCore

/// CLA-303 (Jason "ok" 14:26 JST 12-14): after each loop of the main menu's 8 covers, the next 8.
@Suite struct MainArtLoopTests {
    /// A loop of 8 covers, and how long before its end the next set starts.
    static let period = mainArtSlot * Double(mainArtCount), lead = mainArtFade + 0.3

    /// The main menu on Apple Music with `albums` albums, each with its own cover, and a set
    /// that started at 1000.
    func appleMenu(albums: Int, service: MusicService = .appleMusic) -> AppState {
        var s = mainMenu()
        s.service = service; s.words = service == .appleMusic ? .appleMusic : .spotify
        let songs = (0..<albums).map { i in
            Track(id: "t\(i)", title: "t\(i)", artist: "a", duration: 100, coverID: "c\(i)",
                  album: Album(id: "applemusic:album:\(i)", name: "Album \(i)"))
        }
        s.library = [Playlist(id: s.albumsList, name: "", tracks: songs)]
        s.loadedTracks = [s.albumsList]
        s.songsScope = .libraryOnly
        s.artRow = s.mainRow
        s.refreshArt()
        s.artSetAt = 0
        tick(&s, at: 1000)
        return s
    }

    @discardableResult
    func tick(_ s: inout AppState, at now: Double, moves: Bool = true, dice: Int = 7) -> [Effect] {
        var env = Dependencies(now: { now }, random: { _ in dice })
        env.artMoves = { moves }
        return reduceDeep(&s, .tick, env)
    }

    func covers(_ art: [Track]) -> [String] { art.compactMap(\.coverID) }

    @Test func theNextSetTakesOverAtTheEndOfTheLoop() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theNextSetTakesOverAtTheEndOfTheLoop") }

        var s = appleMenu(albums: 12)
        let first = covers(s.mainArt)
        #expect(first.count == 8 && s.artSetAt == 1000)
        #expect(s.artLoopUntil == 1000 + Self.period - Self.lead)
        let next = covers(s.nextArt)
        #expect(next.count == 8)
        tick(&s, at: s.artLoopUntil - 0.1)
        #expect(covers(s.mainArt) == first)  // not yet
        let due = s.artLoopUntil
        tick(&s, at: due + 0.1)
        #expect(covers(s.mainArt) == next)
        // The 4 covers that did not show come first; no cover fades to itself.
        #expect(Set(next.prefix(4)).isDisjoint(with: first) && next.first != first.last)
        // The new set starts its own loop, and the set after it is known at once.
        #expect(s.artSetAt == due + 0.1 && s.artLoopUntil == due + 0.1 + Self.period - Self.lead)
        #expect(s.nextArt.count == 8 && s.nextArt.first?.coverID != s.mainArt.last?.coverID)
    }

    @Test func withSixteenCoversTheNextSetHasNoneOfTheLast() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withSixteenCoversTheNextSetHasNoneOfTheLast") }

        let s = appleMenu(albums: 16)
        #expect(Set(covers(s.nextArt)).isDisjoint(with: covers(s.mainArt)))
    }

    /// A pool of 8 or fewer covers loops as before: nothing is due.
    @Test func eightCoversOrFewerKeepTheirSet() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) eightCoversOrFewerKeepTheirSet") }

        var s = appleMenu(albums: 8)
        let first = covers(s.mainArt)
        #expect(s.artLoopUntil == 0 && s.nextArt.isEmpty)
        tick(&s, at: 5000)
        #expect(covers(s.mainArt) == first && s.artLoopUntil == 0)
    }

    @Test func spotifyKeepsItsSet() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) spotifyKeepsItsSet") }

        let s = appleMenu(albums: 12, service: .spotify)
        #expect(s.artLoopUntil == 0 && s.nextArt.isEmpty)
    }

    @Test func theTickIsDueAtTheEndOfTheLoopOnly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTickIsDueAtTheEndOfTheLoopOnly") }

        let s = appleMenu(albums: 12)
        var quiet = s
        quiet.artLoopUntil = 0  // the other timers alone
        let due = s.artLoopUntil
        #expect(s.tickDue(at: due + 0.01))
        #expect(s.tickDue(at: due - 0.01) == quiet.tickDue(at: due - 0.01))
    }

    /// Reduce Motion or a hidden app: the set stays, and the next check is a loop later.
    @Test func coversThatDoNotMoveKeepTheirSet() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coversThatDoNotMoveKeepTheirSet") }

        var s = appleMenu(albums: 12)
        let first = covers(s.mainArt), due = s.artLoopUntil
        tick(&s, at: due + 0.1, moves: false)
        #expect(covers(s.mainArt) == first)
        #expect(abs(s.artLoopUntil - (due + Self.period)) < 1e-6)  // one wake-up a loop, on the same clock
    }

    /// CLA-226 (Codex on #873): while the phone's screen is dark, the dark copy holds the main
    /// menu's covers still at the time it went dark. A new set would give it other covers at
    /// another time origin, so the held cover jumped once a loop. The set stays while dark (the
    /// pan goes on underneath), and the next set comes a loop after the screen lights.
    @Test func theSetStaysWhileTheScreenIsDark() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSetStaysWhileTheScreenIsDark") }

        var s = appleMenu(albums: 12)
        s.platform = .phone
        s.keepScreenOn = true
        s.backlightDark = true
        let first = covers(s.mainArt), start = s.artSetAt, due = s.artLoopUntil
        tick(&s, at: due + 0.1)
        #expect(s.backlightDark)  // still dark: the setting is On and the app in front
        #expect(covers(s.mainArt) == first && s.artSetAt == start)
        #expect(abs(s.artLoopUntil - (due + Self.period)) < 1e-6)  // checked again a loop later
        s.backlightDark = false  // lit
        let next = covers(s.nextArt), later = s.artLoopUntil
        tick(&s, at: later + 0.1)
        #expect(covers(s.mainArt) == next)
    }

    /// A row with its own covers has no loop; back on a default row, the loop counts from when
    /// the set started, as the panel's own clock does.
    @Test func aRowWithItsOwnCoversStopsTheLoop() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aRowWithItsOwnCoversStopsTheLoop") }

        var s = appleMenu(albums: 12)
        s.artRow = .nowPlaying
        tick(&s, at: 1010)
        #expect(s.artLoopUntil == 0 && s.nextArt.isEmpty)
        s.artRow = s.mainRow
        tick(&s, at: 1020)
        #expect(s.artLoopUntil == 1000 + Self.period - Self.lead)
    }

    /// Another screen on top: no loop. Back on the main menu, the panel starts over, and so
    /// does the loop.
    @Test func leavingTheMenuStopsTheLoopAndAReturnStartsItAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) leavingTheMenuStopsTheLoopAndAReturnStartsItAgain") }

        var s = appleMenu(albums: 12)
        send(&s, .wheel(-20), now: 1001)
        send(&s, .select, now: 1002)
        #expect(s.top.screen != .main && s.artLoopUntil == 0)
        send(&s, .menu, now: 1030)
        #expect(s.top.screen == .main && s.artSetAt == 1030)
        #expect(s.artLoopUntil == 1030 + Self.period - Self.lead)
    }

    /// The covers are picked again when the library or the song changes: the set that took
    /// over stays.
    @Test func aNewSetStaysWhenTheCoversArePickedAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aNewSetStaysWhenTheCoversArePickedAgain") }

        var s = appleMenu(albums: 12)
        tick(&s, at: s.artLoopUntil + 0.1)
        let shown = s.mainArt
        s.refreshArt()
        #expect(s.mainArt == shown)
    }

    @Test func theFirstOfASetIsNeverTheCoverBefore() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFirstOfASetIsNeverTheCoverBefore") }

        let pool = (0..<9).map { Track(id: "t\($0)", title: "", artist: "", duration: 1, coverID: "c\($0)") }
        for seed in 0..<50 {
            let skip = Set((0..<8).map { "c\($0)" })
            let set = AppState.artSet(pool, skip: skip, avoid: "c7", seed: seed, count: 8)
            #expect(set.first?.coverID == "c8" && set.count == 8 && !set.contains { $0.coverID == "c7" })
        }
        // With nothing to skip, the order of before (`albums`).
        #expect(AppState.artSet(pool, skip: [], avoid: "c7", seed: 3, count: 8) == AppState.albums(pool, seed: 3, count: 8))
    }
}
