import Testing
@testable import ClasifyCore

/// CLA-253 TEST: on the iPhone, an Apple Music account with no subscription signs in, so that a
/// real phone shows whether owned songs play. The Macs stop at Not subscribed, as before.
@Suite struct NoSubscriptionTestLoginTests {
    func phone() -> AppState {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        send(&s, .libraryWords(.appleMusic))
        return s
    }

    @Test func onlyThePhoneHasTheSwitch() {
        #expect(Features(.phone).noSubscriptionLogin)
        #expect(!Features(.mac).noSubscriptionLogin && !Features(.macStore).noSubscriptionLogin)
    }

    @Test func onlyANoSubscriptionAnswerOnThePhonesAppleMusicPasses() {
        let phone = phone()
        #expect(Store.passes(.notPremium, phone))
        #expect(!Store.passes(.denied, phone) && !Store.passes(.failed, phone) && !Store.passes(.ok, phone))
        var mac = AppState()
        mac.service = .appleMusic
        #expect(!Store.passes(.notPremium, mac))
        var store = AppState(platform: .macStore)
        store.service = .appleMusic
        #expect(!Store.passes(.notPremium, store))
    }

    @MainActor @Test func aPhoneLoginWithNoSubscriptionSignsIn() async {
        let lib = FakeLibrary()
        let store = Store(player: FakePlayer(), library: lib, state: phone(), env: Dependencies(now: { 0 }, random: { _ in 0 }))
        lib.loginResult = .failed
        store.send(.launch)
        while store.state.restoring { await Task.yield() }
        lib.loginResult = .notPremium
        store.send(.select)  // Hello: the Apple Music login
        for _ in 0..<10_000 where !store.state.signedIn { await Task.yield() }
        #expect(store.state.signedIn && store.state.top.screen != .premium)
    }
}
