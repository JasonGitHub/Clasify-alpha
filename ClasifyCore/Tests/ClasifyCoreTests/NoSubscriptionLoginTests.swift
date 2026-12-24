import Testing
@testable import ClasifyCore

/// CLA-253 (decided by Jason 17:02 JST 12-13): on the iPhone, an Apple Music account with no
/// subscription signs in and sees its own songs. The Macs stop at Not subscribed, as before.
@Suite struct NoSubscriptionLoginTests {
    func phone() -> AppState {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        send(&s, .libraryWords(.appleMusic))
        return s
    }

    @Test func onlyThePhoneHasTheSwitch() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyThePhoneHasTheSwitch") }

        #expect(Features(.phone).noSubscriptionLogin)
        #expect(!Features(.mac).noSubscriptionLogin && !Features(.macStore).noSubscriptionLogin)
    }

    @Test func onlyANoSubscriptionAnswerOnThePhonesAppleMusicPasses() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyANoSubscriptionAnswerOnThePhonesAppleMusicPasses") }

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

    /// CLA-259: an app start with a saved login restores through `passing` too, so after a
    /// relaunch of a no-subscription account the Artists row hides and artists open as My songs.
    @MainActor @Test func aLaunchRestoreWithNoSubscriptionSetsNoCatalog() async {
        let lib = FakeLibrary()
        lib.loginResult = .notPremium
        let store = Store(player: FakePlayer(), library: lib, state: phone(), env: Dependencies(now: { 0 }, random: { _ in 0 }),
                          platform: .phone)
        store.send(.launch)
        for _ in 0..<1000 where store.state.restoring { await Task.yield() }
        #expect(lib.restoreAsks == [false] && !store.state.restoring)
        #expect(!store.state.catalogPlays && !store.state.artistsOpenPopular)
    }

    /// The Store's login and restore answers go through `passing`: on the phone a "no
    /// subscription" answer becomes a login that worked, on the Mac it stays.
    @MainActor @Test func theStoreLetsThePhoneInAndKeepsTheMacOut() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStoreLetsThePhoneInAndKeepsTheMacOut") }

        let env = Dependencies(now: { 0 }, random: { _ in 0 })
        let phoneStore = Store(player: FakePlayer(), library: FakeLibrary(), state: phone(), env: env,
                               platform: .phone)  // the init sets the platform; .mac is its default
        #expect(phoneStore.passing(.notPremium, token: 0) == .ok && phoneStore.passing(.denied, token: 0) == .denied)
        var mac = AppState()
        mac.service = .appleMusic
        let macStore = Store(player: FakePlayer(), library: FakeLibrary(), state: mac, env: env)
        #expect(macStore.passing(.notPremium, token: 0) == .notPremium)
    }
}
