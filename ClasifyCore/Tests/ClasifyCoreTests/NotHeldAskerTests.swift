import Foundation
import Testing
@testable import ClasifyCore

/// Cover reload loop, plan 2 (Jason's 151 log, 07:19:20-07:19:31: 39-112 loads a second, the same
/// 8-9 large covers up to 19 times, none of them held, large cache full). Log only: the reloads line
/// says where a load of a cover that is not held comes from, the top screen, and the large sizes.
@MainActor struct NotHeldAskerTests {
    @Test func itSaysWhereACoverComesFrom() {
        var asker = NotHeldAsker()
        asker.saw(mainArt: ["a1", "a2"], nextArt: ["n1"], held: ["h1"], playing: ["p1"], at: 100)
        #expect(asker.ask("a2", at: 100) == .init(.mainArtNow))
        #expect(asker.ask("n1", at: 100) == .init(.mainArtNext))
        #expect(asker.ask("h1", at: 100) == .init(.mainArtHeld))
        #expect(asker.ask("p1", at: 100) == .init(.playing))
        #expect(asker.ask("x", at: 100) == .init(.other))
        // The panel's set changes twice: the first set is now an older set, seen last at 100.
        asker.saw(mainArt: ["b1"], nextArt: [], held: ["b1"], playing: [], at: 100.5)
        asker.saw(mainArt: ["c1"], nextArt: [], held: ["c1"], playing: [], at: 101)
        let older = asker.ask("a1", at: 101.4)
        #expect(older.kind == .mainArtOlder && abs((older.age ?? 0) - 1.4) < 0.001)
        #expect(asker.ask("n1", at: 101.4).kind == .mainArtOlder)
        #expect(asker.ask("b1", at: 101.4).kind == .mainArtOlder)
        #expect(asker.ask("c1", at: 101.4) == .init(.mainArtNow))
    }

    @Test func itKeepsOnlyTheNewestSets() {
        var asker = NotHeldAsker()
        for i in 0..<(NotHeldAsker.ringSize + 2) {
            asker.saw(mainArt: ["s\(i)"], nextArt: [], held: [], playing: [], at: Double(i))
        }
        #expect(asker.ask("s0", at: 20).kind == .other)
        #expect(asker.ask("s1", at: 20).kind == .other)
        #expect(asker.ask("s2", at: 20).kind == .mainArtOlder)
    }

    /// No list name or ID in the line.
    @Test func theScreenNameHasNoListName() {
        #expect(NotHeldAsker.screenName(.main, half: true) == "main (half)")
        #expect(NotHeldAsker.screenName(.tracks(playlist: "Secret list"), half: false) == "tracks")
        #expect(NotHeldAsker.screenName(.albumPanel(album: "Secret album"), half: false) == "albumPanel")
    }

    @Test func theReloadsLineNamesTheAskersTheScreenAndTheSizes() {
        var r = CoverReloads()
        r.screen = "artists (half)"
        _ = r.started("a", now: 10, arrivedAt: nil, wanted: false, notHeld: .init(.mainArtOlder, age: 0.4))
        _ = r.started("a", now: 10.1, arrivedAt: 10.05, wanted: false, notHeld: .init(.mainArtOlder, age: 1.4))
        _ = r.started("b", now: 10.2, arrivedAt: 10.15, wanted: false, notHeld: .init(.other))
        _ = r.started("w", now: 10.3, arrivedAt: nil, wanted: true, notHeld: nil)
        r.notHeldLanded(width: 640, height: 640, bytesPerRow: 2560)
        r.notHeldLanded(width: 640, height: 640, bytesPerRow: 2560)
        r.notHeldLanded(width: 836, height: 836, bytesPerRow: 836 * 4)
        #expect(r.tick(now: 11) == "cover reloads: 4 loads in 1000 ms, 1 cover loaded more than once (most 2 times), "
            + "2 loaded again within 1 s of arriving, 0 of them wanted; not held: main art older set 2 (0.4-1.4 s ago), "
            + "other 1; top artists (half); large sizes 640x640 4 B/px 2, 836x836 4 B/px 1")
        // The screen stays for the next count; the rest starts again.
        _ = r.started("a", now: 20, arrivedAt: nil, wanted: false, notHeld: .init(.mainArtNow))
        _ = r.started("a", now: 20.1, arrivedAt: 20.05, wanted: false, notHeld: .init(.mainArtNow))
        #expect(r.tick(now: 21) == "cover reloads: 2 loads in 1000 ms, 1 cover loaded more than once (most 2 times), "
            + "1 loaded again within 1 s of arriving, 0 of them wanted; not held: main art now 2; top artists (half)")
    }

    /// With every load held, the line is as before.
    @Test func noFieldWhenEveryLoadIsHeld() {
        var r = CoverReloads()
        r.screen = "main (half)"
        _ = r.started("a", now: 10, arrivedAt: nil, wanted: true)
        _ = r.started("a", now: 10.1, arrivedAt: 10.05, wanted: true)
        #expect(r.tick(now: 11) == "cover reloads: 2 loads in 1000 ms, 1 cover loaded more than once (most 2 times), "
            + "1 loaded again within 1 s of arriving, 1 of them wanted")
    }

    // MARK: The loop's mechanism, with the real caches (CTO question 2)

    final class Image {}

    /// One second at 30 frames: a view asks for `count` large covers each frame (as `MainArt`'s
    /// TimelineView); a miss starts a load that lands at the next frame, into the real phone caches
    /// (`CoverCaches`). `held`: the loader keeps them outside the caches (`kept`).
    static func loadsInOneSecond(count: Int, cost: Int, held: Bool) -> Int {
        let caches = CoverCaches<Image>(phone: true)
        var kept: [String: Image] = [:]
        var landing: [String] = [], loads = 0
        for _ in 0..<30 {
            for key in landing {
                let image = Image()
                caches.store(image, key: key, width: 640, height: 640, cost: cost)
                if held { kept[key] = image }
            }
            landing = []
            for i in 0..<count {
                let key = "L\(i)"
                if kept[key] == nil, caches.object(key) == nil, !landing.contains(key) {
                    landing.append(key)
                    loads += 1
                }
            }
        }
        return loads
    }

    /// 151 log: 7 large covers fill the 20 MB cache (about 2.8 MB each). 8 covers that are not
    /// held load again every frame; held, each loads once; 7 fit and load once.
    @Test func eightLargeCoversNotHeldLoadAgainAndAgain() {
        let cost = 2_800_000
        #expect(Self.loadsInOneSecond(count: 8, cost: cost, held: false) >= 30)
        #expect(Self.loadsInOneSecond(count: 8, cost: cost, held: true) == 8)
        #expect(Self.loadsInOneSecond(count: 7, cost: cost, held: false) == 7)  // fits: no loop
    }
}
