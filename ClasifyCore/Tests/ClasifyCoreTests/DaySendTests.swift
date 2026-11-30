import Foundation
import Testing
@testable import ClasifyCore

/// CLA-205: a part of the day goes out every `daySendEvery` while the app is open, as at a quit.
extension DayActiveTests {
    func parts(_ sent: [BetaEvent]) -> [DayUse] {
        sent.compactMap { if case .dayActive(let d, _, _, _) = $0 { d } else { nil } }
    }

    @Test func theSendIsDueAtTheStartThenEvery15Minutes() {
        var s = playing()
        #expect(s.daySendDue(at: at(10)))  // the first one at the start
        _ = events(&s, .daySend, now: at(10))
        #expect(s.daySendAt == at(10) + daySendEvery && daySendEvery == 900)
        #expect(!s.daySendDue(at: at(10) + 899) && s.daySendDue(at: at(10) + 900))
    }

    /// Each part has only the new numbers, so the parts add up to the day. A song that plays on
    /// over a send counts once.
    @Test func partsAddUpAndASongThatPlaysOnCountsOnce() {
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
}
