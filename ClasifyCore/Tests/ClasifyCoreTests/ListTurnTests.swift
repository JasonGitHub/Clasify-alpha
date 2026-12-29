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
            var s = LetterListsTests().state(screen, ListTurnTests.names, on: on)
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
    /// 30 names for each of A to L, so two circles of the wheel do not reach the end.
    nonisolated static let names = "ABCDEFGHIJKL".flatMap { c in (10..<40).map { "\(c)name \($0)" } }
    static let lists: [Screen] = [.artists, .albums, .tracks(playlist: Playlist.songsID)]

    /// Every step that moves clicks once, in each phase of a turn.
    @Test func eachStepThatMovesClicksOnce() {
        for screen in Self.lists {
            let r = Rig(screen)
            #expect(r.steps(5, gap: 0.3) == "ccccc", "\(screen): slow")
            #expect(r.steps(29) == String(repeating: "c", count: 29) && r.letter, "\(screen): the two circles (30 steps with the last slow one), the last step too")
            #expect(r.steps(6) == "-c-c-c", "\(screen): letters")
            #expect(r.steps(4, by: -1) == "-c-c" && r.letter, "\(screen): a turn back under the letter")
            #expect(r.steps(4, gap: 0.4) == "-c-c" && r.letter, "\(screen): slow under the letter")
            #expect(r.steps(3, by: -1, gap: 0.6) == "ccc" && !r.letter, "\(screen): after the letter")
        }
    }

    /// Under the letter: a click on each second step, on every step through the last letter's
    /// items, and silence only on the last item and on the first.
    @Test func atTheEndsOfTheListTheStepsAreSilent() {
        for screen in Self.lists {
            let r = Rig(screen)
            _ = r.steps(30)
            let on = r.steps(40), back = r.steps(40, by: -1)
            #expect(on.wholeMatch(of: /(-c)+cc+-----+/) != nil, "\(screen) \(on)")
            #expect(back.wholeMatch(of: /(-c)+-----+/) != nil, "\(screen) \(back)")
        }
    }

    /// Cover Flow is silent at its ends too.
    @Test func coverFlowIsSilentAtItsEndsToo() {
        let r = Rig(.coverFlow)
        #expect(r.store.state.wheelFollows)
        _ = r.steps(16)
        #expect(r.letter)
        let on = r.steps(70)
        #expect(on.wholeMatch(of: /c?(-c)+cc+-----+/) != nil, "\(on)")
    }

    // MARK: the play log

    @Test func theLineTellsWhatEachStepDid() {
        let r = Rig(.artists)
        _ = r.steps(1, gap: 0.4)
        _ = r.steps(29)
        r.clock.now += 0.01
        for _ in 0..<2 { r.store.send(.wheel(1)) }  // two steps in one touch sample
        _ = r.steps(5)
        #expect(r.lines.isEmpty)
        r.clock.now += 1.1
        r.store.send(.tick)
        let line = r.lines.first ?? ""
        #expect(line.hasPrefix("list turn: steps 37, moved 33, clicks 33, ") && line.contains(", +new +50 +50 "), "\(line)")
        #expect(line.hasSuffix(" +50 L+50 L+10. L+0 L+50. L+50 L+50. L+50 L+50."), "\(line)")
        #expect(r.clicks == 33)
        r.clock.now += 1.1
        r.store.send(.tick)
        #expect(r.lines.count == 1)
    }

    @Test func aLongTurnGivesALinePerFortySteps() {
        let r = Rig(.albums, clicker: false)
        _ = r.steps(100, by: -1)
        #expect(r.lines.count == 2 && r.lines.allSatisfy { $0.hasPrefix("list turn: steps 40, moved 0, clicks 0, ") && $0.hasSuffix("!") })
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
