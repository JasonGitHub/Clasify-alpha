import Testing
@testable import ClasifyCore

/// #1491 (Jason "build it in the next Dev version to let me try?" 20:50 JST 12-29): the iPhone's
/// big letter follows the thumb, the same in Artists, Albums, Songs and Cover Flow. The Mac does not change.
/// Off on the iPhone too since 2026-12-30: these tests turn it on (`AppState.newFastSpinOn`, by
/// `LetterListsTests.state`). What ships: `StoreFastSpinTests`.
@MainActor @Suite struct LetterThumbTests {
    static let names = LetterListsTests.names + (0..<9).map { "Zebra \($0)" }
    static let screens: [Screen] = [.artists, .albums, .tracks(playlist: Playlist.songsID), .coverFlow]
    typealias Rig = WheelClickRuleTests.Rig

    /// The letter shows, on `letter`, just after a step. The last step was at `clock.now`.
    func lettered(_ screen: Screen, on letter: String = "D") -> Rig {
        let r = Rig(screen, .phone) { $0 = LetterListsTests().state(screen, Self.names) }
        _ = r.steps(screen == .coverFlow ? 16 : 30, 1, gap: 0.05)
        #expect(Self.letter(r) != nil, "\(screen)")
        for _ in 0..<60 where Self.letter(r) != letter { _ = r.step((Self.letter(r) ?? "") < letter ? 1 : -1, gap: 0.05) }
        #expect(Self.letter(r) == letter && r.store.state.letterSteps == 0, "\(screen)")
        return r
    }
    static func letter(_ r: Rig) -> String? { r.store.state.listLetter ?? r.store.state.coverFlowLetter }
    func thumb(_ r: Rig, _ touch: LetterThumb.Touch, after wait: Double) {
        r.clock.now += wait
        r.store.send(.wheelThumb(touch))
    }
    /// The app's tick after `wait` more seconds; whether the letter still shows.
    func shows(_ r: Rig, after wait: Double) -> Bool {
        r.clock.now += wait
        if r.store.state.tickDue(at: r.clock.now) { r.store.send(.tick) }
        return Self.letter(r) != nil
    }

    // MARK: 1. the start

    @Test func theTurnThatStartsIt() {
        #expect(FastSpin.phoneLists == FastSpin(steps: 30, time: 1.6, oneWay: true))
        for (screen, steps, time) in [(Screen.artists, 30, 1.6), (.albums, 30, 1.6), (.coverFlow, 15, 1.0)] {
            for (total, comes) in [(time - 0.01, true), (time + 0.02, false)] {
                let r = Rig(screen, .phone) { $0 = LetterListsTests().state(screen, Self.names) }
                if screen == .coverFlow { r.store.send(.wheelFollow(turned: 0)) }
                _ = r.steps(steps - 1, 1, gap: total / Double(steps - 1))
                #expect(Self.letter(r) == nil, "\(screen): \(steps - 1) steps")
                _ = r.step(1, gap: total / Double(steps - 1))
                #expect((Self.letter(r) != nil) == comes, "\(screen): \(steps) steps in \(total) s")
            }
        }
    }

    // MARK: 2. one letter per two steps

    @Test func twoStepsPerLetterWithOneClickAndATurnBackStartsAgain() async {
        for screen in Self.screens {
            await Task.yield()  // the timed tests share the main actor
            let r = lettered(screen)
            #expect(r.steps(4, 1, gap: 0.1) == "-c-c" && Self.letter(r) == "F", "\(screen)")
            #expect(r.steps(1, 1, gap: 0.1) == "-" && r.steps(1, -1, gap: 0.1) == "-" && Self.letter(r) == "F", "\(screen): one on, one back")
            #expect(r.steps(1, -1, gap: 0.1) == "c" && Self.letter(r) == "E", "\(screen): the second step back")
            #expect(r.steps(1, -1, gap: 0.1) == "-" && r.steps(2, 1, gap: 0.1) == "-c" && Self.letter(r) == "F", "\(screen)")
        }
    }

    // MARK: 3. it stays while the thumb moves

    @Test func theFourDegrees() {
        func moved(_ to: Double, _ from: Double, _ since: Double = 1) -> Bool { LetterThumb.moved(to: to, from: from, since: since) }
        #expect(!moved(3.9, 0) && moved(4, 0) && moved(10, 14) && moved(9, 0, 0.05) && !moved(9, 0, 0.04))
        // A resting thumb that shakes by 1.5 degrees has a long path, and does not move.
        let shakes = (0..<200).map { 50 + ($0.isMultiple(of: 2) ? 1.5 : -1.5) }
        #expect(!shakes.contains { moved($0, 50) })
    }

    @Test func aSlowThumbKeepsItAndRestEndsIt() async {
        for screen in Self.screens {
            await Task.yield()  // the timed tests share the main actor
            let r = lettered(screen)
            let row = r.store.state.top.sel
            for _ in 0..<5 {  // 4 degrees each 0.45 s: under 9 degrees a second
                thumb(r, .moved, after: 0.45)
                #expect(Self.letter(r) == "D" && r.store.state.top.sel == row, "\(screen)")
            }
            #expect(shows(r, after: 0.49), "\(screen)")
            #expect(!shows(r, after: 0.02), "\(screen): 0.5 s of rest")
            #expect(r.steps(3, 1, gap: 0.2) == "ccc" && r.store.state.top.sel == row + 3, "\(screen): then row by row")
        }
    }

    @Test func aLiftEndsItSoonerAndATouchAgainKeepsIt() async {
        for screen in Self.screens {
            await Task.yield()  // the timed tests share the main actor
            var r = lettered(screen)
            thumb(r, .lifted, after: 0.1)
            #expect(shows(r, after: 0.34) && !shows(r, after: 0.02), "\(screen): 0.35 s after the lift")
            r = lettered(screen)
            thumb(r, .lifted, after: 0.1)
            thumb(r, .down, after: 0.3)
            #expect(shows(r, after: 0.45), "\(screen): the touch again keeps it")
            #expect(r.steps(2, 1, gap: 0.04) == "-c" && Self.letter(r) == "E", "\(screen)")
            // A touch that comes after the end, before the app's tick, does not bring it back.
            thumb(r, .lifted, after: 0.1)
            thumb(r, .down, after: 0.36)
            #expect(Self.letter(r) == nil, "\(screen)")
        }
    }

    /// The steps that brought the letter do not count again: a few quick steps after it move rows.
    @Test func afterTheEndTheNextLetterNeedsAWholeTurn() async {
        for screen in Self.screens {
            await Task.yield()  // the timed tests share the main actor
            let r = lettered(screen), whole = screen == .coverFlow ? 15 : 30
            #expect(!shows(r, after: 0.51))
            _ = r.steps(whole - 1, -1, gap: 0.03)
            #expect(Self.letter(r) == nil, "\(screen)")
            _ = r.step(-1, gap: 0.03)
            #expect(Self.letter(r) != nil, "\(screen)")
        }
    }

    @Test func withNoLetterTheThumbDoesNothing() {
        for touch in LetterThumb.Touch.allCases {
            var s = LetterListsTests().state(.artists)
            send(&s, .tick, now: 200)
            let before = s
            #expect(send(&s, .wheelThumb(touch), now: 200).isEmpty && s == before, "\(touch)")
            #expect(!Action.wheelThumb(touch).isUserInput && !Action.wheelThumb(touch).isWheelFollow)
        }
    }

    // MARK: 4. the last letter

    /// Jason 16:16 JST 12-29: "if it is at Z, but there are still items, then there should be clicking."
    @Test func theWheelGoesOnThroughTheLastLettersItems() async {
        for screen in Self.screens {
            await Task.yield()  // the timed tests share the main actor
            let r = lettered(screen, on: "Z"), last = r.store.state.rows(for: r.store.state.top).count - 1
            #expect(r.store.state.top.sel == last - 8, "\(screen): the first item of Z")
            let on = r.turn(1, gap: 0.05)
            #expect(WheelClickRuleTests.toTheEnd(on) && r.store.state.top.sel == last, "\(screen): \(on), row \(r.store.state.top.sel) of \(last)")
            #expect(Self.letter(r) == "Z", "\(screen): the letter stays while the wheel turns")
            #expect(r.steps(2, -1, gap: 0.05) == "-c" && Self.letter(r) != "Z", "\(screen): back is by letter")
        }
    }

    @Test func aTurnBackEndsOnTheFirstItem() async {
        for screen in Self.screens {
            await Task.yield()  // the timed tests share the main actor
            let r = lettered(screen)
            let back = r.turn(-1, gap: 0.05)
            #expect(back.wholeMatch(of: /(-c)+-----/) != nil && r.store.state.top.sel == 0 && Self.letter(r) == "#", "\(screen): \(back)")
        }
    }

    // MARK: the exact end in the Store

    /// One wait at a time, for the letter's end; none after another screen, a log out or a reset.
    @Test func noWaitIsLeftOnceTheLetterEnds() async {
        for screen in Self.screens {
            await Task.yield()  // the timed tests share the main actor
            for action in [Action.menu, .select, .reset, .holdHome, .accountChanged] {
                let r = lettered(screen)
                #expect(r.store.letterEnd.wait != nil, "\(screen)")
                r.store.send(action)
                #expect(r.store.state.letterUntil == 0 && r.store.letterEnd.wait == nil, "\(screen) \(action)")
            }
        }
    }

    @Test func theStoreEndsTheLetterOnTime() async {
        /// Waits that the test ends by hand.
        actor Waits {
            var asked: [Double] = [], open: [CheckedContinuation<Void, Never>] = []
            func wait(_ s: Double) async { asked.append(s); await withCheckedContinuation { open.append($0) } }
            func endAll() { open.forEach { $0.resume() }; open = [] }
        }
        let waits = Waits(), clock = Rig.Clock()
        var env = Dependencies(now: { clock.now }, random: { _ in 0 })
        env.sleep = { await waits.wait($0) }
        var s = LetterListsTests().state(.artists, Self.names)
        s.platform = .phone
        let library = FakeLibrary()
        library.words = .appleMusic
        let store = Store(player: FakePlayer(), library: library, state: s, env: env, platform: .phone)
        func until(_ count: Int) async { while await waits.asked.count < count { await Task.yield() } }
        for _ in 0..<30 { clock.now += 0.05; store.send(.wheel(1)) }
        await until(1)
        clock.now += 0.3
        store.send(.wheelThumb(.moved))  // later: the same wait goes on
        clock.now += 0.201
        await waits.endAll()
        await until(2)
        #expect(store.state.letterUntil > 0)
        clock.now += 0.1
        store.send(.wheelThumb(.lifted))  // 0.35 s from here: later than before, so still the same wait
        clock.now += 0.2
        store.send(.wheelThumb(.down))
        store.send(.wheelThumb(.lifted))  // sooner than the touch's 0.5 s
        await waits.endAll()
        await until(3)
        clock.now += 0.352
        await waits.endAll()
        while store.state.letterUntil > 0 { await Task.yield() }
        #expect(store.letterEnd.wait == nil && store.state.listLetter == nil)
        let asked = await waits.asked
        #expect(asked.allSatisfy { $0 > 0 && $0 <= 0.502 } && abs((asked.first ?? 0) - 0.501) < 1e-9, "\(asked)")
    }

    // MARK: the Mac as today

    /// The covers that a scripted turn reaches on the Mac, written down from main b025e3b9.
    @Test func theMacIsAsBefore() {
        for platform in [Platform.mac, .macStore] {
            let f = Features(platform)
            #expect(f.letterThumb == nil && f.fastSpin == .mac && !f.letterLists && letterTime == 1)
            var s = withCoverFlow(["1989", "24 Hours"] + "ABCDEFGHZ".flatMap { c in (0..<4).map { "\(c)name \($0)" } })
            s.platform = platform
            send(&s, .select, now: 150)
            s.top.sel = 2
            var now = 200.0, seen: [String] = []
            for (count, d, gap) in [(8, 1, 0.05), (3, 1, 0.8), (2, -1, 0.3), (1, 1, 1.1), (12, 1, 0.05), (9, -1, 0.05), (2, -1, 1.1)] {
                for _ in 0..<count {
                    now += gap
                    send(&s, .wheel(d), now: now)
                    for touch in LetterThumb.Touch.allCases { send(&s, .wheelThumb(touch), now: now) }
                    seen.append("\(s.top.sel)\(s.coverFlowLetter ?? "")")
                }
            }
            #expect(!s.lettersFollowThumb && s.letterSteps == 0)
            #expect(seen.joined(separator: " ") == "3 4 5 6 7 8B 10C 14D 18E 22F 26G 22F 18E 22F 26G 30H 34Z 34Z 34Z 34Z 34Z 34Z 34Z 34Z 34Z 34Z "
                + "30H 26G 22F 18E 14D 10C 6B 2A 0# 0# 0#", "\(platform)")
        }
    }
}
