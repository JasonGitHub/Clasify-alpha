import Testing
@testable import ClasifyCore

/// #1491: what each wheel step does in Artists, Albums and Songs with the letter jump on, against
/// Cover Flow for the same finger: did it move, did it click, and the play log's line.
@MainActor @Suite struct ListTurnTests {
    /// A phone store on a screen, with its clock, its clicks and its play log.
    @MainActor final class Rig {
        final class Clock: @unchecked Sendable { var now = 200.0 }  // safe: only the main actor uses it here
        let clock = Clock(), store: Store, log = PlayLog()
        var clicks = 0
        private var degrees = 0.0, detent = 0.0

        init(_ screen: Screen, clicker: Bool = true, on: Bool = true) {
            var s = LetterListsTests().state(screen, on: on)
            s.clicker = clicker
            let clock = clock, library = FakeLibrary()
            library.words = .appleMusic
            store = Store(player: FakePlayer(), library: library, state: s,
                          env: Dependencies(now: { clock.now }, random: { _ in 0 }), platform: .phone)
            log.start()
            store.playLog = log
            store.onWheelStep = { [unowned self] in if store.state.clicker { clicks += 1 } }  // as `PhoneHaptics.step`
            if screen == .coverFlow { turn(0.001) }  // the touch that starts the follow
        }
        var letter: Bool { store.state.letterUntil > 0 }
        var lines: [String] {
            log.text.split(separator: "\n").compactMap { line in line.range(of: "list turn: ").map { String(line[$0.lowerBound...]) } }
        }
        /// One touch sample, by `ClickWheel`'s rule: a list gets one `.wheel` per 24 degrees,
        /// Cover Flow one `.wheelFollow` per sample. Whether it moved, and its clicks.
        @discardableResult func turn(_ by: Double, after wait: Double = 0.05) -> (moved: Bool, clicks: Int) {
            clock.now += wait
            let row = store.state.top.sel, before = clicks
            if store.state.wheelFollows {
                degrees += by
                store.send(.wheelFollow(turned: degrees))
            } else {
                detent += by
                while detent >= 24 { detent -= 24; store.send(.wheel(1)) }
                while detent <= -24 { detent += 24; store.send(.wheel(-1)) }
            }
            return (store.state.top.sel != row, clicks - before)
        }
        /// `count` steps, each in its own touch sample: "c" moved with one click, "-" neither.
        func steps(_ count: Int, by sign: Double = 1, gap: Double = 0.05) -> String {
            (0..<count).map { _ in
                switch turn(24 * sign, after: gap) {
                case (true, 1): "c"
                case (false, 0): "-"
                case let (moved, clicks): "(moved \(moved), clicks \(clicks))"
                }
            }.joined()
        }
    }
    static let lists: [Screen] = [.artists, .albums, .tracks(playlist: Playlist.songsID)]

    /// Every step that moves clicks once, in each phase of a turn.
    @Test func eachStepThatMovesClicksOnce() {
        for screen in Self.lists {
            let r = Rig(screen)
            #expect(r.steps(5, gap: 0.3) == "ccccc", "\(screen): slow")
            #expect(r.steps(15) == "ccccccccccccccc" && r.letter, "\(screen): the full circle, its last step too")
            #expect(r.steps(3) == "ccc", "\(screen): letters")
            #expect(r.steps(2, by: -1) == "cc" && r.letter, "\(screen): a turn back under the letter")
            #expect(r.steps(2, gap: 0.8) == "cc" && r.letter, "\(screen): slow under the letter")
            #expect(r.steps(2, by: -1, gap: 1.2) == "cc" && !r.letter, "\(screen): after the letter")
        }
    }

    /// The silence of #1491: at the last letter, and then at the first, the thumb turns on and
    /// nothing moves. Under the letter a list is as long as its letters: 13 here, some 26 in a
    /// large library, under two turns of the wheel.
    @Test func atTheEndsOfTheListTheStepsAreSilent() {
        for screen in Self.lists {
            let r = Rig(screen)
            _ = r.steps(15)
            let on = r.steps(20), back = r.steps(20, by: -1)
            #expect(on.hasPrefix("ccc") && on.hasSuffix("--------") && !on.contains("-c"), "\(screen) \(on)")
            #expect(back.hasPrefix("ccc") && back.hasSuffix("------") && !back.contains("-c"), "\(screen) \(back)")
        }
    }

    /// Cover Flow is silent at its ends too.
    @Test func coverFlowIsSilentAtItsEndsToo() {
        let r = Rig(.coverFlow)
        #expect(r.store.state.wheelFollows)
        _ = r.steps(16)
        #expect(r.letter)
        let on = r.steps(20)
        #expect(on.hasPrefix("ccc") && on.hasSuffix("----") && !on.contains("-c"), "\(on)")
    }

    // MARK: the play log

    @Test func theLineTellsWhatEachStepDid() {
        let r = Rig(.artists)
        _ = r.steps(1, gap: 0.4)
        _ = r.steps(14)
        r.clock.now += 0.01
        for _ in 0..<2 { r.store.send(.wheel(1)) }  // two steps in one touch sample
        for _ in 0..<20 { _ = r.steps(1) }
        #expect(r.lines.isEmpty)
        r.clock.now += 1.1
        r.store.send(.tick)
        let line = r.lines.first ?? ""
        #expect(line.hasPrefix("list turn: steps 37, moved ") && line.contains(", +new +50 +50 "), "\(line)")
        #expect(line.contains(" +50 L+50 L+10 L+0 L+50 ") && line.hasSuffix(" L+50! L+50!"), "\(line)")
        let moved = 37 - line.filter { $0 == "!" }.count
        #expect(line.contains("moved \(moved), clicks \(moved), ") && r.clicks == moved)
        r.clock.now += 1.1
        r.store.send(.tick)
        #expect(r.lines.count == 1)
    }

    @Test func aLongTurnGivesALinePerFortySteps() {
        let r = Rig(.albums, clicker: false)
        _ = r.steps(100, by: -1)
        #expect(r.lines.count == 2 && r.lines.allSatisfy { $0.hasPrefix("list turn: steps 40, moved 0, clicks 0, ") })
        r.store.send(.menu)  // another screen ends it
        #expect(r.lines.count == 3 && r.lines.last?.hasPrefix("list turn: steps 20, ") == true)
    }

    @Test func noLineWithTheJumpOffOrOnOtherLists() {
        for r in [Rig(.artists, on: false), Rig(.settings), Rig(.coverFlow)] {
            _ = r.steps(45)
            r.store.send(.menu)
            #expect(r.lines.isEmpty)
        }
    }
}
