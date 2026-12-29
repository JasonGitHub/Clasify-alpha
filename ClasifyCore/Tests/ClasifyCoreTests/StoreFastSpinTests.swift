import Testing
@testable import ClasifyCore

/// The iPhone's fast spin as in the App Store and in build 206 (Jason 00:07 JST 2026-12-30): Cover Flow
/// has the letter, one letter per step, for 1 s after the last step; the lists have none (`LetterListsTests`).
@Suite struct StoreFastSpinTests {
    /// The covers and letters of one scripted turn: a full circle, slow steps under the letter, a turn
    /// back, a rest that ends it, the last letter, and back to the first. `drag`: the thumb's own turn.
    func turn(drag: Bool) -> (seen: String, clicks: Int, state: AppState) {
        var s = withCoverFlow(["1989", "24 Hours"] + "ABCDEFGHZ".flatMap { c in (0..<4).map { "\(c)name \($0)" } })
        s.platform = .phone
        send(&s, .select, now: 150)
        s.top.sel = 2
        var now = 200.0, seen: [String] = [], clicks = 0, degrees = 0.0
        if drag { send(&s, .wheelFollow(turned: 0), now: now) }
        for (count, d, gap) in [(16, 1, 0.05), (3, 1, 0.8), (2, -1, 0.3), (1, 1, 1.1), (16, 1, 0.05), (20, -1, 0.05), (2, -1, 1.1)] {
            for _ in 0..<count {
                now += gap
                send(&s, .tick, now: now)
                let before = s
                degrees += 24 * Double(d)
                send(&s, drag ? .wheelFollow(turned: degrees) : .wheel(d), now: now)
                clicks += before.top.sel == s.top.sel ? 0 : 1
                seen.append("\(s.top.sel)\(s.coverFlowLetter ?? "")")
            }
        }
        return (seen.joined(separator: " "), clicks, s)
    }

    /// Written down from build 206's code (cf42cfdd): one letter per step, with the wheel and with the thumb's turn.
    @Test func coverFlowIsAsInTheStore() {
        let f = Features(.phone)
        #expect(f.letterThumb == nil && !f.letterLists && f.fastSpin == FastSpin(steps: 15, time: 1, oneWay: true) && letterTime == 1)
        for drag in [false, true] {
            let t = turn(drag: drag)
            #expect(t.state.features == f && !t.state.lettersFollowThumb && t.clicks == 45, "\(t.clicks)")
            #expect(t.seen == "3 4 5 6 7 8 9 10 11 12 13 14 15 16 17D 18E 22F 26G 30H 26G 22F 23 24 25 26 27 28 29 30 31 32 33 34 35 36 "
                + "37Z 37Z 37Z 30H 26G 22F 18E 14D 10C 6B 2A 0# 0# 0# 0# 0# 0# 0# 0# 0# 0# 0# 0# 0 0", "drag \(drag): \(t.seen)")
        }
    }

    /// The letter ends 1 s after the last step; the thumb's touch, moves and lift change nothing.
    @Test func theLetterEndsOneSecondAfterTheLastStep() {
        var s = CoverFlowFullCircleTests().phoneFlow()
        CoverFlowFullCircleTests().spin(&s, 15, from: 200, gap: 0.05)
        #expect(s.letterUntil == 200 + 14 * 0.05 + 1 && s.coverFlowLetter != nil)
        let before = s
        for touch in LetterThumb.Touch.allCases { send(&s, .wheelThumb(touch), now: 200.9) }
        #expect(s == before)
        send(&s, .tick, now: 201.69)
        #expect(s.coverFlowLetter != nil)
        send(&s, .tick, now: 201.71)
        #expect(s.coverFlowLetter == nil)
    }
}
