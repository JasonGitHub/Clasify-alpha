import Testing
@testable import ClasifyCore

/// The hidden Click lab switch (Jason's TestFlight test of the speaker click calibration,
/// 12-18): 7 Center presses within 3 s on About's top step turn `clicklab.on` on or off.
@Suite struct ClickLabSwitchTests {
    /// The phone on About, opened from Settings at `now`.
    func phoneAbout(at now: Double = 1000) -> AppState {
        var s = mainMenu()
        s.platform = .phone
        s.stack.append(Frame(screen: .settings))
        s.top.sel = s.rows(for: s.top).firstIndex(of: .about) ?? -1
        send(&s, .select, now: now)
        #expect(s.top.screen == .about && s.top.off == 0)
        return s
    }

    /// `count` Center presses, `gap` seconds apart, from `start`.
    func press(_ s: inout AppState, _ count: Int, from start: Double, gap: Double = 0.3) {
        for i in 0..<count { send(&s, .select, now: start + Double(i) * gap) }
    }

    @Test func sixPressesDoNothingSevenTurnItOnSevenMoreTurnItOff() {
        var s = phoneAbout()
        press(&s, 6, from: 1002)
        #expect(!s.clickLab && s.toast.isEmpty)
        s = phoneAbout()
        press(&s, 7, from: 1002)
        #expect(s.clickLab && s.toast == "Click lab on" && s.top.screen == .about)
        #expect(s.settings.clickLab)  // saved by the Store with the other settings
        press(&s, 7, from: 1010)
        #expect(!s.clickLab && s.toast == "Click lab off" && !s.settings.clickLab)
    }

    @Test func sevenPressesOverMoreThan3sDoNothing() {
        var s = phoneAbout()
        press(&s, 7, from: 1002, gap: 0.55)  // 3.3 s from the first to the last
        #expect(!s.clickLab && s.toast.isEmpty)
        press(&s, 7, from: 1010, gap: 0.49)  // 2.94 s
        #expect(s.clickLab)
    }

    @Test func theCountStartsAgainWhenAboutCloses() {
        var s = phoneAbout()
        press(&s, 4, from: 1002)
        send(&s, .menu, now: 1003.3)
        #expect(s.top.screen == .settings && s.aboutPresses.isEmpty)
        send(&s, .select, now: 1003.4)  // About again
        #expect(s.top.screen == .about)
        press(&s, 3, from: 1003.5, gap: 0.1)  // 4 + 3 within 3 s, but About closed between
        #expect(!s.clickLab)
    }

    @Test func onlyTheTopStepCounts() {
        var s = phoneAbout()
        press(&s, 3, from: 1002)
        send(&s, .wheel(1), now: 1003)
        press(&s, 4, from: 1003.1, gap: 0.05)  // the Status step: Report a Problem, not the switch
        send(&s, .wheel(-1), now: 1003.4)
        press(&s, 4, from: 1003.5, gap: 0.1)
        #expect(!s.clickLab)
    }

    /// Codex P3 on #1027: a turn away from the top step and back starts the count again, also
    /// with no press on the other step.
    @Test func aTurnAwayAndBackStartsTheCountAgain() {
        var s = phoneAbout()
        press(&s, 6, from: 1002, gap: 0.2)
        send(&s, .wheel(1), now: 1003.1)
        #expect(s.aboutPresses.isEmpty)
        send(&s, .wheel(-1), now: 1003.2)
        press(&s, 1, from: 1003.3)
        #expect(!s.clickLab)
    }

    /// The capybara wakes and waves on each press as before: the same state as a count that never
    /// reaches 7 (`without` drops its count before each press), but for the switch's own parts.
    @Test func eachPressActsOnTheCapybaraAsBefore() {
        var with = phoneAbout(), without = phoneAbout()
        for t in [1000.2, 1000.8, 1001.5, 1002, 1002.3, 1002.6, 1002.9, 1003.2, 1003.5, 1040, 1040.3] {
            without.aboutPresses = []
            let a = send(&with, .select, now: t), b = send(&without, .select, now: t)
            #expect(a == b)
            #expect(with.aboutWaveAt == without.aboutWaveAt && with.aboutIdleAt == without.aboutIdleAt)
            #expect(with.aboutIdleHold == without.aboutIdleHold && with.stack == without.stack)
        }
        #expect(with.clickLab && !without.clickLab)
    }

    @Test func theMacHasNoSwitch() {
        #expect(Features(.phone).clickLab && !Features(.mac).clickLab && !Features(.macStore).clickLab)
        var s = ReducerTests().openAbout()
        press(&s, 7, from: 1002)
        #expect(!s.clickLab && s.aboutPresses.isEmpty)
        var mac = AppState()
        var saved = Settings()
        saved.clickLab = true
        mac.settings = saved
        #expect(!mac.clickLab)
    }

    @Test func theFlagIsSavedOnlyWhenOn() {
        let store = FakeSettings()
        #expect(!Settings(from: store).clickLab)
        var v = Settings()
        v.save(to: store)
        #expect(store.values["clicklab.on"] == nil)  // off writes no key
        v.clickLab = true
        v.save(to: store)
        #expect(store.values["clicklab.on"] == "true" && Settings(from: store).clickLab)
        v.clickLab = false
        v.save(to: store)
        #expect(store.values["clicklab.on"] == nil)
    }
}
