import Testing
@testable import ClasifyCore

/// Jason 02:34-02:35 JST 12-18 ("Let's say third party thing on Mac? And remove it from iOS?",
/// "Like Spotify", "Ok"): the Mac's About row is "Third-Party Licenses"; the iPhone has no such
/// row (it links no librespot), so its About scrolls one step less and its end is the legal text.
@Suite struct ThirdPartyLicensesTests {
    func phoneAbout() -> AppState {
        var s = ReducerTests().openAbout()
        s.platform = .phone
        return s
    }

    @Test func onlyTheMacsHaveTheRow() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyTheMacsHaveTheRow") }

        #expect(Features(.mac).licenses && Features(.macStore).licenses && !Features(.phone).licenses)
        #expect(ReducerTests().openAbout().aboutLastStep == AppState.aboutSteps)
        #expect(phoneAbout().aboutLastStep == AppState.aboutSteps - 1)
    }

    /// The phone's About stops at step 2 (the legal text), and a press there does not open the
    /// list: the capybara waves, as on the rows above.
    @Test func thePhoneAboutEndsAfterTheStatusRowAndOpensNoList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneAboutEndsAfterTheStatusRowAndOpensNoList") }

        var s = phoneAbout()
        for _ in 0..<6 { send(&s, .wheel(1), now: 1005) }
        #expect(s.top.off == 2)
        send(&s, .select, now: 1006)
        #expect(s.top.screen == .about && s.aboutWaveAt == 1006)
        #expect(!s.stack.contains { $0.screen == .licenses })
    }

    /// The Mac keeps 3 steps and opens the list from step 2, as before.
    @Test func theMacStillOpensTheList() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacStillOpensTheList") }

        var s = ReducerTests().openAbout()
        send(&s, .wheel(1), .wheel(1), now: 1006)
        send(&s, .select, now: 1007)
        #expect(s.top.screen == .licenses)
    }
}
