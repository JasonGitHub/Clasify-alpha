import Foundation
import Testing
@testable import ClasifyCore

/// CLA-97 (Jason 15:55 JST 12-04): `day_active` says how the person gave input: wheel steps by
/// trackpad, mouse wheel, drag and keys, and 3D turn starts by two fingers and by drag.
@Suite struct InputWayTests {
    let day = DayActiveTests()

    @Test func eachWayCountsOnItsOwn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) eachWayCountsOnItsOwn") }

        var s = mainMenu()
        _ = day.events(&s, .inputUsed(.wheelTrackpad), .inputUsed(.wheelTrackpad), .inputUsed(.wheelMouse), .inputUsed(.wheelDrag),
                       .inputUsed(.wheelKeys), .inputUsed(.wheelKeys), .inputUsed(.wheelKeys), .inputUsed(.turn3DTrackpad),
                       .inputUsed(.turn3DDrag), now: day.at(10))
        #expect(s.today?.inputs == [2, 1, 1, 3, 1, 1] && s.today?.day == 20261119)
    }

    /// The count changes nothing on the screen: the `.wheel` next to it does that.
    @Test func theCountMovesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCountMovesNothing") }

        var s = mainMenu()
        let before = s.top
        _ = day.events(&s, .inputUsed(.wheelMouse), now: day.at(10))
        #expect(s.top == before)
    }

    @Test func aDayWithOnlyTheseCountsSendsNothingByItself() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aDayWithOnlyTheseCountsSendsNothingByItself") }

        var s = mainMenu()
        _ = day.events(&s, .inputUsed(.wheelDrag), now: day.at(10))
        #expect(s.today?.hadUse == false)
        #expect(day.events(&s, .tick, now: day.at(9, day: 20)).isEmpty)  // the next day
    }

    @Test func theCountsGoOutWithTheDay() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCountsGoOutWithTheDay") }

        var s = mainMenu()
        _ = day.events(&s, .inputUsed(.wheelKeys), .inputUsed(.turn3DDrag), .menuBarClick(shown: true), now: day.at(10))
        let sent = day.events(&s, .tick, now: day.at(9, day: 20))
        guard sent.count == 1 else { Issue.record("no day_active"); return }
        let p = sent[0].properties
        #expect(p["wheel_keys"] == .number(1) && p["turn3d_drag"] == .number(1))
        #expect(p["wheel_trackpad"] == .number(0) && p["wheel_mouse"] == .number(0) && p["wheel_drag"] == .number(0)
            && p["turn3d_trackpad"] == .number(0))
    }

    @Test func eachCountStopsAtTheCap() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) eachCountStopsAtTheCap") }

        var s = mainMenu()
        _ = day.events(&s, .inputUsed(.wheelMouse), now: day.at(10))
        s.today?.inputs[1] = inputCap
        _ = day.events(&s, .inputUsed(.wheelMouse), now: day.at(10))
        #expect(s.today?.inputs[1] == inputCap)
    }

    /// A wheel step writes nothing: the counts save with the next other change or a quit.
    @Test func theCountsSaveWithTheNextChangeAndAtAQuit() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCountsSaveWithTheNextChangeAndAtAQuit") }

        var s = mainMenu()
        _ = day.events(&s, .menuBarClick(shown: true), now: day.at(10))
        _ = day.events(&s, .inputUsed(.wheelTrackpad), now: day.at(10))
        #expect(s.savedToday?.inputs == [0, 0, 0, 0, 0, 0])
        _ = day.events(&s, .menuBarClick(shown: false), now: day.at(10))
        #expect(s.savedToday?.inputs == [1, 0, 0, 0, 0, 0])
        _ = day.events(&s, .inputUsed(.wheelTrackpad), now: day.at(10))
        let sent = day.events(&s, .willQuit(openSeconds: nil), now: day.at(10) + 5)
        guard case .dayActive(let d, _, _, _, _)? = sent.first else { Issue.record("no day_active at quit"); return }
        #expect(d.inputs[0] == 2 && s.settings.today == s.today)
    }

    @Test func theCountsSaveAndAnOldSavedDayReadsAsZero() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCountsSaveAndAnOldSavedDayReadsAsZero") }

        var d = DayUse(day: 20261119, weekday: 5)
        d.songs = 1
        d.inputs = [1, 2, 3, 4, 5, 6]
        #expect(d.saved.hasSuffix("|0,0.0|1,2,3,4,5,6") && DayUse(saved: d.saved) == d)
        let old = "20261119|5|3|0,0,0,0||Spotify|1,2,3|0,0,0,0,0,0,0,0,0;0;|2,1,1,7|0,0.0"
        #expect(DayUse(saved: old)?.inputs == [0, 0, 0, 0, 0, 0])
        #expect(DayUse(saved: old + "|1,2,3") == nil)
    }

    @Test func theNamesAreTheSixOfTheDoc() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theNamesAreTheSixOfTheDoc") }

        #expect(InputWay.allCases.map(\.property)
            == ["wheel_trackpad", "wheel_mouse", "wheel_drag", "wheel_keys", "turn3d_trackpad", "turn3d_drag"])
    }
}
