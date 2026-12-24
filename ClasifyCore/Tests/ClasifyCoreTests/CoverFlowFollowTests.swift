import Foundation
import Synchronization
import Testing
@testable import ClasifyCore

/// CLA-370 (Jason "ok" 23:51 JST 12-17, mock "New"): on the phone, Cover Flow's strip follows the
/// thumb on the wheel (`.wheelFollow`, `WheelFollow`): a part of a cover per degree, a rest
/// between covers, the middle cover past each half, the lift's glide, the full circle's letter.
@Suite struct CoverFlowFollowTests {
    /// The phone's Cover Flow on 40 albums ("Album 00" to "Album 39", so the sorted list keeps their
    /// order), on album 20, so no turn here stops at an end.
    func phoneFlow() -> AppState {
        var s = withCoverFlow((0..<40).map { "Album " + ($0 < 10 ? "0" : "") + "\($0)" })
        s.platform = .phone
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t20")
        send(&s, .wheel(1), .select, now: 150)
        #expect(s.top.screen == .coverFlow && s.top.sel == 20)
        return s
    }

    func turn(_ s: inout AppState, _ degrees: Double, at now: Double) {
        send(&s, .wheelFollow(turned: degrees), now: now)
    }

    func near(_ a: Double?, _ b: Double, _ gap: Double = 1e-9) -> Bool {
        a.map { abs($0 - b) <= gap } ?? false
    }

    @Test func onlyThePhoneFollows() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePhoneFollows") }

        #expect(Features(.phone).coverFlowFollow)
        #expect(!Features(.mac).coverFlowFollow && !Features(.macStore).coverFlowFollow)
        #expect(Action.wheelFollow(turned: 0).isUserInput && Action.wheelFollowEnd.isUserInput)
    }

    @Test func aTurnMovesTheStripByAPartOfACover() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTurnMovesTheStripByAPartOfACover") }

        var s = phoneFlow()
        #expect(s.wheelFollows)
        turn(&s, 9.6, at: 200)  // 9.6 of 24 degrees
        #expect(near(s.wheelFollow?.place, 20.4) && s.top.sel == 20)
        #expect(near(s.wheelShownPos(at: 200), 20))  // the spring starts where the strip was
        #expect(near(s.wheelShownPos(at: 201), 20.4, 0.0005))  // and comes to the turn's place
        let half = s.wheelShownPos(at: 200.15) ?? 0
        #expect(half > 20.2 && half < 20.4)  // the 0.15 spring: most of the way in 0.15 s
    }

    @Test func theMiddleCoverChangesPastTheHalf() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMiddleCoverChangesPastTheHalf") }

        var s = phoneFlow()
        turn(&s, 11.9, at: 200)
        #expect(s.top.sel == 20)
        turn(&s, 13.5, at: 200.1)  // past the half by more than `hysteresis` (1.2 degrees)
        #expect(s.top.sel == 21 && s.coverFlowAlbum == s.coverFlowAlbums[21].id)
        turn(&s, 37, at: 200.2)
        #expect(s.top.sel == 21)
        turn(&s, 37.5, at: 200.3)
        #expect(s.top.sel == 22)
        turn(&s, 10, at: 200.4)  // back: past the half the other way
        #expect(s.top.sel == 20)
    }

    /// CTO on the plan: a thumb that wobbles on a half clicks once (the wheel's click and tap).
    @MainActor @Test func aWobbleOnTheHalfClicksOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aWobbleOnTheHalfClicksOnce") }

        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: phoneFlow(),
                          env: Dependencies(now: { 200 }, random: { _ in 0 }), platform: .phone)
        var steps = 0, moves = 0
        store.onWheelStep = { steps += 1 }
        store.onFlowMoved = { moves += 1 }
        for degrees in [11.0, 13.5, 11.5, 13.4, 11.0, 13.8, 12.2] { store.send(.wheelFollow(turned: degrees)) }
        #expect(store.state.top.sel == 21 && steps == 1 && moves == 1)
    }

    @Test func theStripRestsBetweenCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStripRestsBetweenCovers") }

        var s = phoneFlow()
        turn(&s, 9.6, at: 200)
        send(&s, .tick, now: 200.6)
        #expect(s.wheelFollow?.still == true)  // the skin draws no frames while it holds
        send(&s, .tick, now: 204)  // no time limit
        #expect(near(s.wheelFollow?.place, 20.4) && s.top.sel == 20 && near(s.wheelShownPos(at: 204), 20.4))
        turn(&s, 12, at: 205)
        #expect(s.wheelFollow?.still == false)
    }

    @Test func theEndsHoldWithNoPull() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theEndsHoldWithNoPull") }

        var s = phoneFlow()
        // 20 covers on, one 24-degree part every 0.1 s (no full circle in 1 s), then 5 more.
        for i in 1...25 { turn(&s, 24 * Double(i), at: 200 + 0.1 * Double(i)) }
        #expect(near(s.wheelFollow?.place, 39) && s.top.sel == 39 && s.letterUntil == 0)
        turn(&s, 600 - 6, at: 203)  // back at once: no dead turn after the end
        #expect(near(s.wheelFollow?.place, 38.75) && s.top.sel == 39)
        // The first album the same way.
        var t = phoneFlow()
        for i in 1...25 { turn(&t, -24 * Double(i), at: 200 + 0.1 * Double(i)) }
        #expect(near(t.wheelFollow?.place, 0) && t.top.sel == 0)
    }

    @Test func theFollowSpringIs015AndTheGlideStays03() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFollowSpringIs015AndTheGlideStays03") }

        let glide = CoverFlowSpring(at: 0, target: 1, now: 0)
        let w = CoverFlowSpring.omega, dt = 0.1
        #expect(glide.response == 0.3)
        #expect(abs(glide.pos(at: dt) - (1 + (-1 + (-w) * dt) * exp(-w * dt))) < 1e-12)  // the built curve
        let follow = CoverFlowSpring(at: 0, target: 1, now: 0, response: WheelFollow.response)
        #expect(follow.pos(at: dt) > glide.pos(at: dt))
        #expect(follow.rests(at: 0.4) && !glide.rests(at: 0.4))
    }

    @Test func theLiftGlidesToTheMiddleCoverWithItsSpeed() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLiftGlidesToTheMiddleCoverWithItsSpeed") }

        var s = phoneFlow()
        turn(&s, 9.6, at: 200)
        turn(&s, 33.6, at: 200.05)  // 21.4: moving fast
        guard let before = s.wheelFollow?.spring else { Issue.record("a follow"); return }
        send(&s, .wheelFollowEnd, now: 200.1)
        guard let after = s.wheelFollow?.spring else { Issue.record("the glide"); return }
        #expect(s.top.sel == 21 && after.target == 21 && after.response == CoverFlowSpring.response)
        #expect(abs(after.pos(at: 200.1) - before.pos(at: 200.1)) < 1e-9)
        #expect(abs(after.speed(at: 200.1) - before.speed(at: 200.1)) < 1e-9 && abs(before.speed(at: 200.1)) > 1)
        #expect(!s.wheelFollowDue(at: 200.2))
        #expect(s.wheelFollowDue(at: 202) && s.tickDue(at: 202))
        send(&s, .tick, now: 202)
        #expect(s.wheelFollow == nil && s.wheelShownPos(at: 202) == nil && s.top.sel == 21)
    }

    @Test func aTurnDuringTheGlideKeepsItsSpeed() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTurnDuringTheGlideKeepsItsSpeed") }

        var s = phoneFlow()
        turn(&s, 33.6, at: 200)
        send(&s, .wheelFollowEnd, now: 200.05)
        let glide = s.wheelFollow?.spring
        turn(&s, 2, at: 200.1)  // a new turn: from the glide's place and speed
        #expect(s.wheelFollow?.liftedAt == nil && near(s.wheelFollow?.place, 21 + 2.0 / 24))
        #expect(near(s.wheelShownPos(at: 200.1), glide?.pos(at: 200.1) ?? 0))
        #expect(abs((s.wheelFollow?.spring.speed(at: 200.1) ?? 0) - (glide?.speed(at: 200.1) ?? 1)) < 1e-9)
    }

    @Test func aFullCircleShowsTheLetter() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFullCircleShowsTheLetter") }

        var s = phoneFlow()
        for i in 1...14 { turn(&s, 24 * Double(i), at: 200 + Double(i) / 15) }
        #expect(s.letterUntil == 0 && s.top.sel == 34)  // 336 degrees
        turn(&s, 359, at: 200.99)
        #expect(s.letterUntil == 0)
        let drawn = s.wheelShownPos(at: 201) ?? 0
        turn(&s, 360, at: 201)  // the full circle, 1.0 s after its first step
        #expect(s.letterUntil > 0 && s.coverFlowLetter != nil)
        #expect(s.top.sel == 35, "the letter starts on the middle cover, with no step of its own")
        #expect(near(s.wheelFollow?.place, 35) && near(s.wheelShownPos(at: 201), drawn))  // no jump
        #expect(near(s.wheelShownPos(at: 201.5), 35, 0.0005))  // under the letter strip, on the middle cover
        // While it shows, each 24 degrees is a letter step, as built.
        let jump = AppState.letterJump(from: 35, by: 1, in: s.coverFlowAlbums)
        turn(&s, 383, at: 201.2)
        #expect(s.top.sel == 35)
        turn(&s, 384, at: 201.3)
        #expect(s.top.sel == jump && near(s.wheelFollow?.place, Double(jump)))
    }

    @Test func lessThanACircleInASecondOrATurnBackShowsNoLetter() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) lessThanACircleInASecondOrATurnBackShowsNoLetter") }

        var s = phoneFlow()
        for i in 1...35 { turn(&s, 10 * Double(i), at: 200 + Double(i) / 36) }  // 350 degrees
        #expect(s.letterUntil == 0)
        var t = phoneFlow()
        for i in 1...8 { turn(&t, 24 * Double(i), at: 200 + Double(i) * 0.03) }
        for i in 1...14 { turn(&t, 192 - 24 * Double(i), at: 200.24 + Double(i) * 0.03) }  // 14 back
        #expect(t.letterUntil == 0)
        turn(&t, 192 - 24 * 15, at: 200.69)
        #expect(t.letterUntil > 0)
    }

    @Test func afterTheLetterTheFollowStartsFromTheLanding() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) afterTheLetterTheFollowStartsFromTheLanding") }

        var s = phoneFlow()
        for i in 1...15 { turn(&s, 24 * Double(i), at: 200 + Double(i) / 15) }
        #expect(s.letterUntil > 0)
        send(&s, .tick, now: 202.5)  // the letter has gone
        #expect(s.letterUntil == 0)
        let landed = s.top.sel
        turn(&s, 360 + 9.6, at: 203)
        #expect(near(s.wheelFollow?.place, Double(landed) + 0.4) && s.top.sel == landed)
        #expect(near(s.wheelShownPos(at: 203), Double(landed)))  // from the landing cover, no jump
    }

    @Test func theLiftDuringTheLetterLeavesTheBuiltLetter() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLiftDuringTheLetterLeavesTheBuiltLetter") }

        var s = phoneFlow()
        for i in 1...15 { turn(&s, 24 * Double(i), at: 200 + Double(i) / 15) }
        let drawn = s.wheelShownPos(at: 201.01) ?? 0
        send(&s, .wheelFollowEnd, now: 201.01)  // just after the letter came
        #expect(s.letterUntil > 0 && s.wheelFollow?.liftedAt == 201.01)
        #expect(near(s.wheelShownPos(at: 201.01), drawn))  // the glide under the letter strip goes on
        send(&s, .tick, now: 201.8)
        #expect(s.wheelFollow == nil && s.letterUntil > 0)
    }

    /// CTO Q1: Select, Play and MENU act on the cover nearest to the turn's place, and end the follow.
    @Test func centerPlayAndMenuActOnTheNearestCover() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) centerPlayAndMenuActOnTheNearestCover") }

        var s = phoneFlow()
        turn(&s, 9.6, at: 200)  // 20.4
        send(&s, .select, now: 200.1)
        #expect(s.top.screen == .albumPanel(album: s.coverFlowAlbums[20].id) && s.wheelFollow == nil)
        var t = phoneFlow()
        turn(&t, 14, at: 200)  // 20.58
        send(&t, .select, now: 200.1)
        #expect(t.top.screen == .albumPanel(album: t.coverFlowAlbums[21].id))
        var u = phoneFlow()
        turn(&u, 14, at: 200)
        send(&u, .menu, now: 200.1)
        #expect(u.wheelFollow == nil && u.top.screen != .coverFlow)
    }

    @Test func aFingerStartsWhereTheFollowDrawsTheStrip() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFingerStartsWhereTheFollowDrawsTheStrip") }

        var s = phoneFlow()
        turn(&s, 9.6, at: 200)
        let shown = s.wheelShownPos(at: 200.05) ?? 0
        send(&s, .flowDrag(travel: 0), now: 200.05)
        guard case .drag(let start, _)? = s.flowGesture else { Issue.record("a drag"); return }
        #expect(abs(start - shown) < 1e-9 && s.wheelFollow == nil)
    }

    @Test func theMacAndOtherScreensAreUnchanged() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacAndOtherScreensAreUnchanged") }

        var mac = withCoverFlow((0..<40).map { "Album " + ($0 < 10 ? "0" : "") + "\($0)" })
        mac.current = TrackRef(playlist: Playlist.likedSongsID, track: "t20")
        send(&mac, .wheel(1), .select, now: 150)
        turn(&mac, 30, at: 200)
        #expect(mac.top.sel == 20 && mac.wheelFollow == nil && !mac.wheelFollows)
        send(&mac, .wheel(1), now: 201)
        #expect(mac.top.sel == 21)  // the wheel's step as built
        var menu = mainMenu()
        menu.platform = .phone
        let sel = menu.top.sel
        turn(&menu, 30, at: 200)
        #expect(menu.top.sel == sel && menu.wheelFollow == nil)
        // The phone's wheel steps on Cover Flow as built (Reduce Motion).
        var s = phoneFlow()
        send(&s, .wheel(1), now: 200)
        #expect(s.top.sel == 21 && s.wheelFollow == nil)
    }

    /// CTO on the plan: the cover loads see the follow's moves as the wheel's steps, and a hold
    /// between two covers as a rest on the middle cover.
    @Test func theCoverLoadsSeeTheFollowAsWheelSteps() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCoverLoadsSeeTheFollowAsWheelSteps") }

        func hundred() -> AppState {
            var s = withCoverFlow((0..<100).map { "A" + ($0 < 10 ? "00" : "0") + "\($0)" })
            s.library[0].tracks = s.library[0].tracks.enumerated().map { i, t in
                var t = t
                t.coverID = "c\(i)"
                t.largeCoverID = "L\(i)"
                return t
            }
            s.platform = .phone
            send(&s, .select, now: 150)
            s.top.sel = 50
            return s
        }
        func look(_ loads: inout CoverFlowLoads, _ s: AppState, _ now: Double) -> [String] {
            loads.look(sel: s.coverFlowFrame?.sel, drawn: { s.coverFlowCovers(large: false) }, around: { s.coverFlowCovers(large: true) },
                       visible: { s.coverFlowVisibleCovers }, loading: 0, now: now)
        }
        var wheel = hundred(), follow = hundred()
        var a = CoverFlowLoads(), b = CoverFlowLoads()
        _ = look(&a, wheel, 200)
        _ = look(&b, follow, 200)
        // Three covers on: wheel steps, and a turn that stops at 53.4 and holds there.
        for (i, at) in [200.3, 200.6, 200.9].enumerated() {
            send(&wheel, .wheel(1), now: at)
            turn(&follow, 24 * Double(i) + 13.5, at: at)
            #expect(wheel.top.sel == follow.top.sel)
            _ = look(&a, wheel, at)
            _ = look(&b, follow, at)
        }
        turn(&follow, 3 * 24 + 9.6, at: 201)  // 53.4: the middle stays 53
        for at in [201.25, 201.5, 202.5] {
            send(&wheel, .tick, now: at)
            send(&follow, .tick, now: at)
            #expect(wheel.coverFlowCovers(large: true) == follow.coverFlowCovers(large: true))
            #expect(wheel.coverFlowVisibleCovers == follow.coverFlowVisibleCovers)
            #expect(wheel.coverFlowLoadOrder(near: 30, ahead: 1) == follow.coverFlowLoadOrder(near: 30, ahead: 1))
            _ = look(&a, wheel, at)
            _ = look(&b, follow, at)
        }
        send(&wheel, .menu, now: 203)
        send(&follow, .menu, now: 203)
        let wheelLines = look(&a, wheel, 203), followLines = look(&b, follow, 203)
        #expect(wheelLines.first?.hasPrefix("cover flow: 3 moves") == true)  // the play log counts per cover
        #expect(wheelLines == followLines)
    }

    /// The fake clock, locked as the store reads it.
    final class Clock: Sendable {
        let time = Mutex(200.0)
        var now: Double { time.withLock { $0 } }
        func set(_ t: Double) { time.withLock { $0 = t } }
    }

    @MainActor @Test func theStoreWritesOneLogLinePerFollow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStoreWritesOneLogLinePerFollow") }

        let clock = Clock()
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: phoneFlow(),
                          env: Dependencies(now: { clock.now }, random: { _ in 0 }), platform: .phone)
        let log = PlayLog()
        log.start()
        store.playLog = log
        store.send(.wheelFollow(turned: 9.6))  // 20.4
        clock.set(200.5)
        store.send(.wheelFollow(turned: 14))  // after a 0.5 s rest between covers; 20.58: cover 21
        clock.set(200.6)
        store.send(.wheelFollowEnd)
        clock.set(202)
        store.send(.tick)
        #expect(store.state.wheelFollow == nil)
        #expect(log.text.contains("wheel follow: turned 14°, covers 1, rests 1, longest rest 0.5 s, at end 0, letter 0, lift gap 0.42, 2.00 s"))
    }
}
