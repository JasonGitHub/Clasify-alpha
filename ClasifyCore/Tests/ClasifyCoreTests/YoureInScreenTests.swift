import Testing
@testable import ClasifyCore

/// CLA-276 (Jason 00:28 JST 12-14): the iPhone shows no "You’re in" after a login that worked;
/// it goes on at once, where the beat would go. The Mac keeps the beat (card AX, change 175).
@Suite struct YoureInScreenTests {
    func phone(setupDone: Bool) -> AppState {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        send(&s, .libraryWords(.appleMusic))
        s.setupDone = setupDone
        s.hintsDone = Set(Hint.allCases)
        return s
    }

    @Test func onlyTheMacHasTheScreen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyTheMacHasTheScreen") }

        #expect(Features(.mac).youreInScreen && Features(.macStore).youreInScreen)
        #expect(!Features(.phone).youreInScreen)
    }

    @Test func aFirstPhoneLoginGoesStraightToGettingYourMusic() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aFirstPhoneLoginGoesStraightToGettingYourMusic") }

        var s = phone(setupDone: false)
        send(&s, .launch, .restored(token: 1, ok: false), .select, now: 100)  // Hello: the login starts
        let fx = send(&s, .authDone(token: s.top.token, ok: true), now: 101)
        #expect(fx.contains(.prefetch))
        #expect(s.signedIn && s.top.screen == .yourMusic && s.top.loading && s.beatUntil == 0)
    }

    /// #1289: a set-up phone whose restore fails (never asked for access) plays the first run
    /// again: Hello, then straight to "Getting your music", with no "You're in" beat.
    @Test func aLaterPhoneLoginGoesStraightToGettingYourMusic() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLaterPhoneLoginGoesStraightToGettingYourMusic") }

        var s = phone(setupDone: true)
        send(&s, .launch, .restored(token: 1, ok: false), now: 100)
        #expect(s.top.screen == .hello && !s.setupDone)
        send(&s, .select, now: 100)
        send(&s, .authDone(token: s.top.token, ok: true), now: 101)
        #expect(s.signedIn && s.top.screen == .yourMusic && s.top.loading && s.beatUntil == 0)
    }

    @Test func theMacKeepsTheBeat() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMacKeepsTheBeat") }

        var s = afterSetup()
        send(&s, .select, .authDone(token: 1, ok: true), now: 10)
        #expect(s.stack == [Frame(screen: .loggedIn)] && s.beatUntil == 11.5)
    }
}
