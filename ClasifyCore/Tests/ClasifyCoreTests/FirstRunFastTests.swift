import Testing
@testable import ClasifyCore

/// First run 120 (Jason "2 yes figure it out" 16:52 JST 12-18, CTO plan review): the iPhone
/// first run asks the screen for 120 Hz until a time the state gives (`firstRunFastUntil`), so
/// the request never sticks: it ends at the fade's end, after a failed first read's fade, at an
/// account change, and at a cap; away from the front it asks nothing and comes back on return.
@Suite struct FirstRunFastTests {
    let base = FirstRunTests()

    func on(_ body: () -> Void) { AppState.$firstRunFadeOn.withValue(true, operation: body) }

    @Test func helloAsksFromItsLandingForItsOpeningAndWriting() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) helloAsksFromItsLandingForItsOpeningAndWriting") }

        on {
            var s = base.newPhone()
            send(&s, .launch, .restored(token: 1, ok: false), now: 100)
            #expect(s.top.screen == .hello)
            #expect(s.helloOpens)
            let until = 100 + FirstRunFlow.opening + FirstRunFlow.helloFast
            #expect(s.firstRunFastUntil(at: 100) == until)
            #expect(s.firstRunFastUntil(at: until - 0.01) == until)
            #expect(s.firstRunFastUntil(at: until) == nil)  // Hello waits for a press at the built rate
            // A later Hello (a sign-out back to it) has no opening: its writing only.
            s.helloAt = 300
            #expect(s.firstRunFastUntil(at: 300) == 300 + FirstRunFlow.helloFast)
        }
    }

    @Test func noRequestBeforeTheDeviceLandsNorWithTheFlagOffNorOnTheMac() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noRequestBeforeTheDeviceLandsNorWithTheFlagOffNorOnTheMac") }

        on {
            var s = base.newPhone()
            s.arrived = false
            send(&s, .launch, now: 10)
            #expect(s.firstRunFastUntil(at: 11) == nil)
            send(&s, .arrived, now: 12)
            #expect(s.firstRunFastUntil(at: 12) != nil)
        }
        AppState.$firstRunFadeOn.withValue(false) {
            var s = base.newPhone()
            send(&s, .launch, .restored(token: 1, ok: false), now: 100)
            #expect(s.firstRunFastUntil(at: 100) == nil)
        }
        var mac = AppState(platform: .mac)
        send(&mac, .launch, .restored(token: 1, ok: false), now: 100)
        #expect(mac.firstRunFastUntil(at: 100) == nil)
    }

    @Test func theFlowAsksFromAllowToTheEndOfItsFade() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFlowAsksFromAllowToTheEndOfItsFade") }

        on {
            var s = base.newPhone()
            _ = base.allowed(&s)
            // Covers flow: the fade's end is always known (the 12 s cap, until ready comes sooner).
            #expect(base.close(s.firstRunFastUntil(at: 103), 103 + 12 + 1.5 + 2.15))
            base.read(&s, base.songs, now: 105)
            base.otherParts(&s, now: 105)  // ready at 2 s: "You’re all set" at 4.95 s
            let done = 103 + 4.95 + 1.5 + 2.15
            #expect(base.close(s.firstRunFastUntil(at: 105), done))
            send(&s, .tick, now: 109.45)  // the exit: the main menu fades in
            #expect(s.top.screen == .main)
            #expect(base.close(s.firstRunFastUntil(at: 109.5), done))
            #expect(s.firstRunFastUntil(at: done + 1e-6) == nil)  // the fade is over
        }
    }

    @Test func aFailedFirstReadEndsWithItsFadeToTheErrorScreen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFailedFirstReadEndsWithItsFadeToTheErrorScreen") }

        on {
            var s = base.newPhone()
            _ = base.allowed(&s)
            base.read(&s, nil, now: 105)
            let done = 107.95 + FirstRunFlow.exit
            #expect(base.close(s.firstRunFastUntil(at: 106), done))
            send(&s, .tick, now: 107.95)
            #expect(s.top.error)
            #expect(s.firstRunFastUntil(at: done + 1e-6) == nil)
        }
    }

    @Test func anAccountChangeEndsItAtOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAccountChangeEndsItAtOnce") }

        on {
            var s = base.newPhone()
            _ = base.allowed(&s)
            base.read(&s, base.songs, now: 105)
            #expect(s.firstRunFastUntil(at: 106) != nil)
            send(&s, .accountChanged, now: 106)
            #expect(s.firstRunFastUntil(at: 106) == nil)  // the sign-out empties the flow
            send(&s, .accessDenied(token: s.authAttempt), now: 107)
            #expect(s.top.screen == .accessOff)
            #expect(s.firstRunFastUntil(at: 107) == nil)
        }
    }

    @Test func aLibraryThatNeverAnswersStopsAtTheCap() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLibraryThatNeverAnswersStopsAtTheCap") }

        on {
            var s = base.newPhone()
            _ = base.allowed(&s)
            // Covers flow: the 12 s cap ends the flow, well before `fastCap`.
            let done = 103 + FirstRunFlow.setCap + FirstRunFlow.doorsAfter + FirstRunFlow.exit
            #expect(done < 103 + FirstRunFlow.fastCap)
            #expect(base.close(s.firstRunFastUntil(at: done - 0.1), done))
            #expect(s.firstRunFastUntil(at: done) == nil)
        }
    }

    // MARK: the request

    @Test func theRequestAsksUntilItsTimeAndStopsTheLinkThere() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theRequestAsksUntilItsTimeAndStopsTheLinkThere") }

        var r = FrameRateRequest(enabled: true)
        r.fast(until: 10, at: 1)
        #expect(r.wanted(at: 1, gliding: false))
        #expect(r.fastOn(at: 9.99))
        let a = r.tick(at: 9.99, period: 1.0 / 120, gliding: false)
        #expect(a)
        let b = r.tick(at: 10, period: 1.0 / 120, gliding: false)
        #expect(!b)  // the link stops by itself
        #expect(!r.wanted(at: 10, gliding: false))
    }

    @Test func nilOrAnEarlierTimeEndsItThere() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) nilOrAnEarlierTimeEndsItThere") }

        var r = FrameRateRequest(enabled: true)
        r.fast(until: 10, at: 1)
        r.fast(until: nil, at: 2)
        #expect(!r.wanted(at: 2, gliding: false))
        r.fast(until: 10, at: 3)
        r.fast(until: 4, at: 3.5)
        #expect(r.wanted(at: 3.9, gliding: false))
        #expect(!r.wanted(at: 4, gliding: false))
        r.fast(until: 3, at: 5)  // a time already gone asks nothing
        #expect(!r.wanted(at: 5, gliding: false))
    }

    @Test func awayFromTheFrontItAsksNothingAndAsksAgainOnReturn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) awayFromTheFrontItAsksNothingAndAsksAgainOnReturn") }

        var r = FrameRateRequest(enabled: true)
        r.fast(until: 20, at: 1)
        r.setHeld(true, at: 2)
        #expect(!r.wanted(at: 3, gliding: false))
        #expect(r.fastOn(at: 3))  // still on: back in front, the app restarts the link
        r.setHeld(false, at: 4)
        #expect(r.wanted(at: 4, gliding: false))
        #expect(r.phase(from: 1.5, to: 2.5).asked == .heldPart)  // move-120: away for part of it only
        #expect(r.phase(from: 2.5, to: 3.5).asked == .held)
        #expect(r.phase(from: 5, to: 6).asked == .yes)
    }

    @Test func aMoveInsideTheFirstRunDoesNotEndIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aMoveInsideTheFirstRunDoesNotEndIt") }

        var r = FrameRateRequest(enabled: true)
        r.fast(until: 20, at: 1)
        r.moveBegan(seq: 1, length: 0.3, at: 2)
        _ = r.moveEnded(seq: 1)
        #expect(r.wanted(at: 3, gliding: false))
    }

    @Test func theSwitchOffAsksNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSwitchOffAsksNothing") }

        var r = FrameRateRequest(enabled: false)
        r.fast(until: 20, at: 1)
        #expect(!r.wanted(at: 2, gliding: false))
        #expect(r.phase(from: 2, to: 3).asked == .switchOff)
    }

    @Test func aPhaseReportGivesWhatWasAskedThePeriodAndTheTicks() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPhaseReportGivesWhatWasAskedThePeriodAndTheTicks") }

        var r = FrameRateRequest(enabled: true)
        #expect(r.phase(from: 0, to: 1) == .init(asked: .notAsked, period: nil, ticks: 0))
        r.fast(until: 5, at: 1)
        for i in 0..<240 { _ = r.tick(at: 1 + Double(i) / 120, period: 1.0 / 120, gliding: false) }
        let whole = r.phase(from: 1.5, to: 2.5)
        #expect(whole.asked == .yes)
        #expect(whole.ticks == 121)
        #expect(whole.period == 1.0 / 120)
        #expect(r.phase(from: 0.5, to: 2).asked == .part)  // the request began inside the phase
        #expect(r.phase(from: 6, to: 7).asked == .notAsked)
    }

    @MainActor @Test func theSharedRequestSaysWhenTheLinkMustStart() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSharedRequestSaysWhenTheLinkMustStart") }

        var clock = 1.0
        let shared = FrameRateRequests(enabled: true, now: { clock })
        #expect(shared.fast(until: 10))
        clock = 2
        #expect(!shared.fast(until: nil))
        shared.setHeld(true)
        #expect(!shared.fast(until: 10))  // held: the link does not start
        clock = 3
        shared.setHeld(false)
        #expect(shared.request.wanted(at: clock, gliding: false))
    }

    // MARK: the lines

    @Test func theFirstRunLineHasTheLinkAndTheTwoDropCounts() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theFirstRunLineHasTheLinkAndTheTwoDropCounts") }

        let times = [0, 1, 2, 4, 5].map { 10 + Double($0) / 120 }
        let line = FirstRunFrames.line("exit", times: times, draws: [0.001, 0.001, 0.001, 0.001, 0.001],
                                       interval: 1.0 / 60, screenMax: 120, lowPower: false,
                                       link: .init(asked: .yes, period: 1.0 / 120, ticks: 6),
                                       marks: [("menu built", 10.004)])
        let want: String = "first run exit: 42 ms, 5 frames, step p50 8.3 ms, p95 16.7 ms, longest 16.7 ms at +33 ms, "
            + "dropped 0 (60 Hz) / 1 (display), draw p50 1.0 ms, p95 1.0 ms, screen max 120, low power no, "
            + "asked 120 yes, display 8.3 ms, link ticks 6, menu built at +4 ms"
        #expect(line == want)
        // Without the link the line is as before (build 128's form).
        let plain = FirstRunFrames.line("hello", times: times, draws: [], interval: 1.0 / 60, screenMax: 120, lowPower: false)
        #expect(!plain.contains("asked"))
        #expect(!plain.contains("longest"))
        #expect(plain.contains("dropped 0, "))
    }

    @Test func theMoveLineHasTheLinkTicks() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMoveLineHasTheLinkTicks") }

        let times = (0..<27).map { 10 + Double($0) / 120 }
        let line = MoveFrames.line("push", times: times, screenMax: 120, lowPower: false,
                                   request: .init(asked: .yes, period: 1.0 / 120, ticks: 52))
        #expect(line.hasSuffix("asked 120 yes, display 8.3 ms, link ticks 52"))
    }
}
