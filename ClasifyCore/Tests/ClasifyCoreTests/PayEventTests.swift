import Testing
@testable import ClasifyCore

/// Paid flow (CTO 08:29Z 12-07): `pay_shown` and `join_pressed`, launch build only, with no
/// properties but the common ones.
@Suite struct PayEventTests {
    let launch = BetaBuild(signed: 1000, number: 600, launch: true)

    /// The two pay events of an action. Not the shared `send`, which drops `.track` (Codex on #610).
    func events(_ s: inout AppState, _ action: Action, now: Double = 100) -> [BetaEvent] {
        reduceDeep(&s, action, Dependencies(now: { now }, random: { _ in 0 })).compactMap {
            if case .track(let e) = $0, e == .payShown || e == .joinPressed { e } else { nil }
        }
    }

    /// The last free song ends: `pay_shown`. Join myPod: `join_pressed`. Cancel and a second
    /// press: one more `join_pressed`, no second `pay_shown`.
    @Test func theWallAndJoinMyPod() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theWallAndJoinMyPod") }

        var s = playing(0)
        s.beta = launch
        s.activated = false
        s.freeSongs = ["f5", "f6", "f0"]
        #expect(events(&s, .trackEnded(generation: s.playGen)) == [.payShown])
        #expect(events(&s, .select) == [.joinPressed])
        #expect(events(&s, .select).isEmpty)  // Cancel
        #expect(events(&s, .select) == [.joinPressed])
        #expect(BetaEvent.payShown.name == "pay_shown" && BetaEvent.joinPressed.name == "join_pressed")
        #expect(BetaEvent.payShown.properties.isEmpty && BetaEvent.joinPressed.properties.isEmpty)
    }

    /// Sign in in Settings opens the pay screen and the join page at once: both events.
    @Test func signInInSettings() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) signInInSettings") }

        var s = playing(0)
        s.beta = launch
        s.activated = false
        s.stack = [Frame(screen: .main), Frame(screen: .settings)]
        s.top.sel = s.rows(for: s.top).count - 1
        #expect(events(&s, .select) == [.payShown, .joinPressed])
    }

    /// A Join that waits for a sign-out's answer counts at the press, once.
    @Test func aJoinThatWaitsForTheSignOut() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aJoinThatWaitsForTheSignOut") }

        var s = playing(0)
        s.beta = launch
        s.activated = false
        s.signOutPending = true
        s.stack = [Frame(screen: .main), Frame(screen: .settings)]
        s.top.sel = s.rows(for: s.top).count - 1
        #expect(events(&s, .select) == [.payShown, .joinPressed])
        #expect(events(&s, .signedOutOfMyPod(ok: true)).isEmpty)
    }

    /// The link's "It's yours." is no pay screen for this count; a beta build sends neither.
    @Test func notForTheLinkNorABeta() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) notForTheLinkNorABeta") }

        var s = mainMenu()
        s.beta = launch
        s.activated = false
        send(&s, .openKey(String(repeating: "a", count: OpenLink.keyLength)))
        #expect(events(&s, .activation(.active(), request: s.activateRequest), now: 101).isEmpty)
        #expect(s.top.screen == .pay)
        var beta = playing(0)
        beta.beta = BetaBuild(signed: 1000, number: 600)
        beta.stack.append(Frame(screen: .pay))
        #expect(!events(&beta, .select).contains(.joinPressed))
    }
}
