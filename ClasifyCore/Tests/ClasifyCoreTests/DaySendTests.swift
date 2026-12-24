import Foundation
import Testing
@testable import ClasifyCore

/// CLA-205: a part of the day goes out every `daySendEvery` while the app is open, as at a quit.
extension DayActiveTests {
    func parts(_ sent: [BetaEvent]) -> [DayUse] {
        sent.compactMap { if case .dayActive(let d, _, _, _, _) = $0 { d } else { nil } }
    }

    @Test func theSendIsDueAtTheStartThenEvery15Minutes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSendIsDueAtTheStartThenEvery15Minutes") }

        var s = playing()
        #expect(s.daySendDue(at: at(10)))  // the first one at the start
        _ = events(&s, .daySend, now: at(10))
        #expect(s.daySendAt == at(10) + daySendEvery && daySendEvery == 900)
        #expect(!s.daySendDue(at: at(10) + 899) && s.daySendDue(at: at(10) + 900))
    }

    /// Each part has only the new numbers, so the parts add up to the day. A song that plays on
    /// over a send counts once.
    @Test func partsAddUpAndASongThatPlaysOnCountsOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) partsAddUpAndASongThatPlaysOnCountsOnce") }

        var s = playing()
        for t in 0...2 { _ = events(&s, .position(Double(t) + 1, generation: s.playGen), now: at(10) + Double(t)) }
        let first = parts(events(&s, .daySend, now: at(10) + 2.5))
        #expect(first.count == 1 && first.first?.songs == 1 && first.first?.bands == [0, 0, 2, 0])
        #expect(s.today?.songs == 0 && s.today?.seconds == 0 && s.today?.day == 20261119)
        #expect(s.savedToday == s.today)  // the reset is saved at once: a crash now sends nothing twice
        _ = events(&s, .position(4, generation: s.playGen), now: at(10) + 3)  // the same song plays on
        let second = parts(events(&s, .willQuit(openSeconds: 60), now: at(10) + 3.5))
        #expect(second.count == 1 && second.first?.songs == 0 && second.first?.bands == [0, 0, 1, 0])
    }

    /// An empty part sends nothing; a quit or a send just after a send sends nothing more.
    @Test func anEmptyPartSendsNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anEmptyPartSendsNothing") }

        var s = mainMenu()
        #expect(parts(events(&s, .daySend, now: at(10))).isEmpty)
        s = playing()
        _ = events(&s, .position(1, generation: s.playGen), now: at(10))
        _ = events(&s, .position(2, generation: s.playGen), now: at(10) + 1)
        #expect(parts(events(&s, .daySend, now: at(10) + 1)).count == 1)
        s.isPlaying = false
        _ = events(&s, .tick, now: at(10) + 1.2)  // a pause
        #expect(parts(events(&s, .daySend, now: at(10) + 901)).isEmpty)
        #expect(parts(events(&s, .willQuit(openSeconds: 60), now: at(10) + 902)).isEmpty)
    }

    /// Just after midnight the day before waits for the next report, so it goes out whole.
    @Test func theDayBeforeIsNotSplitAtMidnight() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theDayBeforeIsNotSplitAtMidnight") }

        var s = playing()
        _ = events(&s, .position(1, generation: s.playGen), now: at(23, 59) + 58)
        _ = events(&s, .position(2, generation: s.playGen), now: at(23, 59) + 59)
        #expect(parts(events(&s, .daySend, now: at(0, day: 20) + 0.5)).isEmpty && s.today?.day == 20261119)
        #expect(s.daySendAt == at(0, day: 20) + 0.5 + daySendEvery)
        let sent = parts(events(&s, .position(3, generation: s.playGen), now: at(0, day: 20) + 1))
        #expect(sent.count == 1 && sent.first?.day == 20261119 && sent.first?.bands[3] == 2)
    }

    /// Open 3D views, the window and outside music count up to the send in its part, and the rest
    /// in the next. Menu bar clicks go to the part they came in. `app_closed`'s counts are not split.
    @Test func openTimesSplitAtTheSend() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) openTimesSplitAtTheSend") }

        var s = mainMenu()
        let spot = WindowSpot(area: 4, mainScreen: true, screens: 1, width: 1512, height: 982)
        _ = events(&s, .view3D(.turn, open: true), .window(spot), .outsideMusic(playing: true, song: true), .menuBarClick(shown: true), now: at(10))
        let first = parts(events(&s, .daySend, now: at(10) + 60))
        #expect(first.count == 1)
        #expect(first.first?.views[View3D.turn.index] == 60 && first.first?.visible == 60)
        #expect(first.first?.outsideSeconds == 60 && first.first?.outsideSongs == 1 && first.first?.menuBarClicks == 1)
        _ = events(&s, .view3D(.turn, open: false), .window(spot), .outsideMusic(playing: false, song: false), now: at(10) + 90)
        #expect(s.today?.views[View3D.turn.index] == 30 && s.today?.visible == 30)
        #expect(s.today?.outsideSeconds == 30 && s.today?.outsideSongs == 0 && s.today?.menuBarClicks == 0)
        #expect(s.launchUse.outsideSeconds == 90)
    }

    /// CLA-205, requirement 6: the parts of a run add up to what one quit-only run of the same
    /// actions sends. 30 minutes of music with a song change, window reports, a 3D view and a
    /// menu bar click; sends at the start and every 15 minutes.
    @Test func partsAddUpToAQuitOnlyRun() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) partsAddUpToAQuitOnlyRun") }

        let spot = WindowSpot(area: 2, mainScreen: true, screens: 1, width: 1512, height: 982)
        func run(sending: Bool) -> [DayUse] {
            var s = playing()
            var sent: [BetaEvent] = []
            let start = at(10)
            for i in 0...1800 {
                let t = Double(i), now = start + t
                if sending && i % 900 == 0 { sent += events(&s, .daySend, now: now) }
                if i == 600 { s.current?.track = "l1" }  // the next song
                sent += events(&s, .position(i < 600 ? t + 1 : t - 599, generation: s.playGen), now: now)
                if i % 60 == 0 { sent += events(&s, .window(spot), now: now) }
                if i == 100 { sent += events(&s, .view3D(.apart, open: true), .menuBarClick(shown: true), now: now) }
                if i == 1000 { sent += events(&s, .view3D(.apart, open: false), now: now) }
            }
            sent += events(&s, .willQuit(openSeconds: 1801), now: start + 1800.5)
            return parts(sent)
        }
        let split = run(sending: true), whole = run(sending: false)
        #expect(split.count == 3 && whole.count == 1)
        guard let one = whole.first else { return }
        func sum(_ value: (DayUse) -> Double) -> Double { split.map(value).reduce(0, +) }
        #expect(sum { Double($0.songs) } == Double(one.songs) && one.songs == 2)
        #expect(abs(sum(\.seconds) - one.seconds) < 0.001 && one.seconds == 1800)
        #expect(abs(sum(\.visible) - one.visible) < 0.001 && one.visible == 1800.5)
        #expect(abs(sum { $0.views[View3D.apart.index] } - one.views[View3D.apart.index]) < 0.001)
        #expect(sum { Double($0.menuBarClicks) } == Double(one.menuBarClicks) && one.menuBarClicks == 1)
    }

    /// Codex on #535: after a part went out, a rest with only window time (music paused, the
    /// window left open) still goes out at the quit, so the window seconds add up. A launch with
    /// only window time and no use sends nothing, as before.
    @Test func aWindowOnlyRestOfAnActiveDayStillGoesOut() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aWindowOnlyRestOfAnActiveDayStillGoesOut") }

        let spot = WindowSpot(area: 4, mainScreen: true, screens: 1, width: 1512, height: 982)
        var s = playing()
        _ = events(&s, .window(spot), .position(1, generation: s.playGen), now: at(10))
        _ = events(&s, .position(2, generation: s.playGen), now: at(10) + 1)
        #expect(parts(events(&s, .daySend, now: at(10) + 60)).first?.visible == 60)
        s.isPlaying = false
        _ = events(&s, .tick, now: at(10) + 61)  // a pause; the window stays open
        let rest = parts(events(&s, .window(spot), .willQuit(openSeconds: 200), now: at(10) + 120))
        #expect(rest.count == 1 && rest.first?.visible == 60 && rest.first?.songs == 0)
        var idle = mainMenu()
        _ = events(&idle, .window(spot), now: at(10))
        #expect(parts(events(&idle, .daySend, now: at(10) + 60)).isEmpty)
        #expect(parts(events(&idle, .willQuit(openSeconds: 70), now: at(10) + 70)).isEmpty)
    }
}
