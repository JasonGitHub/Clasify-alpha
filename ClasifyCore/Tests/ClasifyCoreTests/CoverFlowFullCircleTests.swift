import Testing
@testable import ClasifyCore

/// CLA-369 (Jason "Ok" 21:30 JST 12-17): on the phone, Cover Flow's big letter starts only after
/// one full wheel circle in one go: 15 steps within 1 s, one way. The Mac keeps 6 within 0.4 s.
@Suite struct CoverFlowFullCircleTests {
    /// Cover Flow on the phone in the middle of 40 albums, so no step stops at an end.
    func phoneFlow() -> AppState {
        var s = withCoverFlow((0..<40).map { "Album \($0)" })
        s.platform = .phone
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t20")
        send(&s, .wheel(1), .select, now: 150)
        return s
    }

    /// `count` wheel steps in direction `d`, `gap` seconds apart, from `start`.
    func spin(_ s: inout AppState, _ count: Int, by d: Int = 1, from start: Double, gap: Double) {
        for i in 0..<count { send(&s, .wheel(d), now: start + Double(i) * gap) }
    }

    @Test func theTurnPerPlatform() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTurnPerPlatform") }

        #expect(Features(.phone).fastSpin == FastSpin(steps: 15, time: 1.0, oneWay: true))
        #expect(Features(.mac).fastSpin == FastSpin(steps: 6, time: 0.4, oneWay: false))
        #expect(Features(.macStore).fastSpin == Features(.mac).fastSpin)
    }

    @Test func fourteenStepsInASecondShowNoLetterTheFifteenthDoes() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) fourteenStepsInASecondShowNoLetterTheFifteenthDoes") }

        var s = phoneFlow()
        spin(&s, 14, from: 200, gap: 1.0 / 14)  // 14 steps in 0.93 s: short of a circle
        #expect(s.letterUntil == 0 && s.coverFlowLetter == nil)
        send(&s, .wheel(1), now: 201.0)  // the 15th, 1.0 s after the first
        #expect(s.letterUntil > 0 && s.coverFlowLetter != nil)
    }

    @Test func aFullCircleOverMoreThanASecondShowsNoLetter() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFullCircleOverMoreThanASecondShowsNoLetter") }

        var s = phoneFlow()
        spin(&s, 15, from: 200, gap: 1.2 / 14)  // 15 steps over 1.2 s
        #expect(s.letterUntil == 0 && s.coverFlowLetter == nil)
    }

    /// Today's quick turn on the phone (6 within 0.25 s) no longer starts it.
    @Test func sixQuickStepsShowNoLetterOnThePhone() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) sixQuickStepsShowNoLetterOnThePhone") }

        var s = phoneFlow()
        spin(&s, 6, from: 200, gap: 0.05)
        #expect(s.letterUntil == 0)
    }

    /// "In one go": a step the other way starts the count again on the phone.
    @Test func aTurnBackStartsTheCountAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTurnBackStartsTheCountAgain") }

        var s = phoneFlow()
        spin(&s, 8, from: 200, gap: 0.03)  // 8 forward
        spin(&s, 14, by: -1, from: 200.24, gap: 0.03)  // then 14 back: 22 steps in 0.63 s, 14 one way
        #expect(s.letterUntil == 0, "the turn back started the count again")
        send(&s, .wheel(-1), now: 200.66)  // the 15th step back
        #expect(s.letterUntil > 0)
    }

    /// The Mac as today: 6 steps within 0.4 s, in either direction.
    @Test func theMacKeepsSixQuickSteps() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacKeepsSixQuickSteps") }

        var s = withCoverFlow((0..<40).map { "Album \($0)" })
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t20")
        send(&s, .wheel(1), .select, now: 150)
        spin(&s, 5, from: 200, gap: 0.05)
        #expect(s.letterUntil == 0)
        send(&s, .wheel(1), now: 200.25)
        #expect(s.letterUntil > 0)
        var t = withCoverFlow((0..<40).map { "Album \($0)" })
        t.current = TrackRef(playlist: Playlist.likedSongsID, track: "t20")
        send(&t, .wheel(1), .select, now: 150)
        spin(&t, 3, from: 200, gap: 0.05)
        spin(&t, 3, by: -1, from: 200.15, gap: 0.05)  // a turn back still counts on the Mac
        #expect(t.letterUntil > 0)
    }

    /// Once the letter shows on the phone, each step keeps it, as today.
    @Test func onceShownEachStepKeepsIt() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onceShownEachStepKeepsIt") }

        var s = phoneFlow()
        spin(&s, 15, from: 200, gap: 0.05)
        #expect(s.letterUntil > 0)
        send(&s, .wheel(-1), now: 201.5)
        #expect(s.letterUntil == 201.5 + letterTime)
    }
}
