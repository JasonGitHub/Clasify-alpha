import Testing
@testable import ClasifyCore

/// The Mac App Store version: the same free songs and lock rules as the launch build, then
/// Apple's in-app purchase (`com.cappyai.mypod.unlock`) on the pay screen. "Join myPod" buys;
/// the Restore line (row 1, wheel or click) restores. StoreKit's answer unlocks or locks.
@Suite struct StorePurchaseTests {
    /// The store app on the main menu, not bought yet.
    func store(_ s: AppState = mainMenu()) -> AppState {
        var s = s
        s.platform = .macStore
        s.activated = false
        return s
    }

    /// The store app on the pay screen: the 3 free songs are used, a 4th song is pressed.
    func atPay() -> AppState {
        var s = store()
        s.freeSongs = ["f5", "f6", "f7"]
        send(&s, openFocus(1))
        send(&s, .wheel(2), .select)
        return s
    }

    @Test func theStoreAppCountsFreeSongsAndWalls() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStoreAppCountsFreeSongsAndWalls") }

        var s = store()
        #expect(s.freeCounts && !s.payGated && s.features.storePurchase)
        #expect(!Features(.mac).storePurchase && !Features(.phone).storePurchase)
        s = atPay()
        #expect(s.top.screen == .pay && s.payStep == .join && s.top.sel == 0 && s.payResume?.track == "f2")
        var bought = store()
        bought.activated = true
        #expect(!bought.freeCounts)
    }

    /// Jason 12-09: a shuffle that waited for its read hits the pay wall over the main menu, and
    /// after "It's yours." MENU on Now Playing goes back to the main menu.
    @Test func aShuffleThatWaitedForItsReadWallsOverTheMainMenu() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aShuffleThatWaitedForItsReadWallsOverTheMainMenu") }

        var s = store()
        s.freeSongs = ["f5", "f6", "f7"]
        send(&s, .play, .tracksLoaded(token: 1, playlist: s.shuffleList, tracks: liked.tracks))
        #expect(s.top.screen == .pay && s.stack.map(\.screen) == [.main, .pay] && s.payResume?.playlist == s.shuffleList)
        send(&s, .select)
        send(&s, .purchaseEnded(flow: s.payFlow, .owned), now: 201)
        send(&s, .tick, now: 201 + payJoinedBeat)
        #expect(s.top.screen == .now && s.stack.count == 2)
        send(&s, .menu)
        #expect(s.top.screen == .main)
    }

    @Test func joinBuysWithStoreKitAndOwnedSaysItsYours() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) joinBuysWithStoreKitAndOwnedSaysItsYours") }

        var s = atPay()
        let fx = send(&s, .select)
        #expect(fx.contains(.buyApp(flow: s.payFlow)) && !fx.contains { $0.isServer } && s.payStep == .waiting)
        #expect(!send(&s, .tick, now: 200).contains { $0.isServer })  // no server checks while Apple's sheet shows
        #expect(!s.payDue(at: 200))  // Codex on #635: no 250 ms ticks while Apple's sheet shows
        send(&s, .purchaseEnded(flow: s.payFlow, .owned), now: 201)
        #expect(s.activated && s.payStep == .joined && !s.freeCounts)
        send(&s, .tick, now: 201 + payJoinedBeat)
        #expect(s.top.screen == .now && s.current?.track == "f2")
    }

    @Test func aCanceledSheetGoesBackToJoinAndAFailureShowsFailed() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCanceledSheetGoesBackToJoinAndAFailureShowsFailed") }

        var s = atPay()
        send(&s, .select)
        send(&s, .purchaseEnded(flow: s.payFlow, .canceled))
        #expect(s.payStep == .join && !s.activated)
        send(&s, .select)
        send(&s, .purchaseEnded(flow: s.payFlow - 1, .failed))  // an older press: nothing
        #expect(s.payStep == .waiting)
        send(&s, .purchaseEnded(flow: s.payFlow, .failed))
        #expect(s.payStep == .failed)
        send(&s, .select)  // "Join myPod" again from the failure
        #expect(s.payStep == .waiting)
        send(&s, .purchaseEnded(flow: s.payFlow, .pending))  // Ask to Buy: it waits
        #expect(s.payStep == .waiting)
        send(&s, .storeOwned(true))  // the parent said yes
        #expect(s.activated && s.payStep == .joined)
    }

    @Test func anOwnedAnswerAfterACancelStillUnlocks() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOwnedAnswerAfterACancelStillUnlocks") }

        var s = atPay()
        send(&s, .select)
        let flow = s.payFlow
        send(&s, .menu)  // Cancel while Apple's sheet shows
        #expect(s.payStep == .join && s.payFlow != flow)
        send(&s, .purchaseEnded(flow: flow, .owned))
        #expect(s.activated && s.payStep == .joined)
    }

    @Test func theWheelMovesToTheRestoreLineAndItRestores() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWheelMovesToTheRestoreLineAndItRestores") }

        var s = atPay()
        send(&s, .wheel(1))
        #expect(s.top.sel == AppState.payRestoreRow)
        send(&s, .wheel(3))
        #expect(s.top.sel == AppState.payRestoreRow)
        send(&s, .wheel(-1))
        #expect(s.top.sel == 0)
        send(&s, .wheel(1))
        let fx = send(&s, .select)
        #expect(fx.contains(.restoreApp(flow: s.payFlow)) && !fx.contains(.buyApp(flow: s.payFlow)) && s.payStep == .waiting)
        send(&s, .wheel(-1))  // no move while it waits
        #expect(s.top.sel == AppState.payRestoreRow)
        send(&s, .purchaseEnded(flow: s.payFlow, .notFound))
        #expect(s.payStep == .failed && s.payNotFound && !s.activated)
        #expect(s.top.sel == 0)  // "Join myPod" is selected again (mock E5)
        send(&s, .wheel(1))
        #expect(send(&s, .select).contains(.restoreApp(flow: s.payFlow)) && !s.payNotFound)
        send(&s, .purchaseEnded(flow: s.payFlow, .owned))
        #expect(s.activated && s.payStep == .joined)
    }

    @Test func theWebsiteBuildsWheelStillDoesNothingOnThePayScreen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWebsiteBuildsWheelStillDoesNothingOnThePayScreen") }

        var s = atPay()
        s.platform = .mac
        s.beta = BetaBuild(signed: 1000, number: 600, launch: true)
        send(&s, .wheel(1))
        #expect(s.top.sel == 0)
        send(&s, .storeOwned(true), .purchaseEnded(flow: s.payFlow, .owned))
        #expect(!s.activated && s.payStep == .join)
    }

    @Test func ownedAtTheStartUnlocksAndARefundLocksAgain() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) ownedAtTheStartUnlocksAndARefundLocksAgain") }

        var s = store()
        send(&s, .storeOwned(false))  // never bought: nothing changes
        #expect(!s.activated && s.freeSongs.isEmpty && s.top.screen == .main)
        send(&s, .storeOwned(true))
        #expect(s.activated && !s.freeCounts && s.top.screen == .main)
        send(&s, .storeOwned(true))  // the same answer again
        #expect(s.activated)
        send(&s, openFocus(1))
        send(&s, .wheel(0), .select)
        #expect(s.top.screen == .now && s.current?.track == "f0")
        send(&s, .storeOwned(false))  // Apple revoked it (a refund)
        #expect(!s.activated && s.payGated && s.top.screen == .pay && s.payResume?.track == "f0")
    }
}

extension Effect {
    /// A call to our activation server, which the store app never makes.
    var isServer: Bool {
        switch self {
        case .checkActivation, .sendActivationAgain, .openActivatePage, .openJoinPage, .claimKey, .signOutOfMyPod: true
        default: false
        }
    }
}
