import Foundation
import Testing
@testable import ClasifyCore

/// Paid flow: the "Open myPod" link, `mypod://open?k=KEY`, joins this Mac to the purchase.
@Suite struct OpenLinkTests {
    let launch = BetaBuild(signed: 1000, number: 600, launch: true)
    let key = String(repeating: "aZ0-_", count: 8) + "abc"  // 43 base64url characters

    func link(_ text: String) -> String? { URL(string: text).flatMap(OpenLink.key(from:)) }

    @Test func onlyTheOneLinkFormGivesAKey() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyTheOneLinkFormGivesAKey") }

        #expect(key.count == OpenLink.keyLength)
        #expect(link("mypod://open?k=\(key)") == key)
        #expect(link("MYPOD://open?k=\(key)") == key)
        #expect(link("mypod://open/?k=\(key)") == key)
        for bad in [
            "mypod://open?k=\(key.dropLast())",  // 42
            "mypod://open?k=\(key)a",  // 44
            "mypod://open?k=\(key.dropLast())=",  // not base64url
            "mypod://open?k=\(key.dropLast())%41",  // percent-encoded
            "mypod://open?k=\(key)&x=1", "mypod://open?x=1&k=\(key)", "mypod://open?K=\(key)",
            "mypod://join?k=\(key)", "mypod://open/x?k=\(key)", "mypod://open?k=\(key)#f",
            "mypod://u@open?k=\(key)", "mypod://open:80?k=\(key)", "https://open?k=\(key)", "mypod://open",
        ] {
            #expect(link(bad) == nil, "\(bad)")
        }
    }

    /// A launch build that is not joined: the key goes to the server, as a status request.
    @discardableResult func opened(_ s: inout AppState) -> [Effect] {
        s.beta = launch
        s.activated = false
        return send(&s, .openKey(key))
    }

    @Test func theKeyGoesToTheServer() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theKeyGoesToTheServer") }

        var s = mainMenu()
        let fx = opened(&s)
        #expect(fx == [.claimKey(key: key, request: s.activateRequest)] && s.payKeyAsked == s.activateRequest)
        // Not in a beta build, and not on a joined Mac.
        var beta = mainMenu()
        beta.activated = false
        #expect(send(&beta, .openKey(key)).isEmpty)
        var joined = mainMenu()
        joined.beta = launch
        joined.activated = true
        #expect(send(&joined, .openKey(key)).isEmpty)
    }

    /// Joined: "It's yours." over the screen that shows, then that screen again.
    @Test func itsYoursOverTheScreenThenBack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) itsYoursOverTheScreenThenBack") }

        var s = mainMenu()
        let below = s.stack
        opened(&s)
        let fx = send(&s, .activation(.active(), request: s.activateRequest), now: 101)
        #expect(s.activated && s.top.screen == .pay && s.payStep == .joined && fx.contains(.showWindow))
        send(&s, .tick, now: 101 + payJoinedBeat)
        #expect(s.stack == below && s.payStep == .join)
    }

    /// On the pay screen after the free songs, the stopped song plays after "It's yours.".
    @Test func onThePayScreenTheStoppedSongPlays() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onThePayScreenTheStoppedSongPlays") }

        var s = playing(0)
        s.beta = launch
        s.activated = false
        s.freeSongs = ["f5", "f6", "f0"]
        send(&s, .trackEnded(generation: s.playGen))
        #expect(s.top.screen == .pay)
        send(&s, .openKey(key))
        send(&s, .activation(.active(), request: s.activateRequest), now: 101)
        #expect(s.payStep == .joined)
        send(&s, .tick, now: 101 + payJoinedBeat)
        #expect(s.top.screen == .now && s.current == TrackRef(playlist: "focus", track: "f0") && s.isPlaying)
    }

    /// A key that does not join (bad, refunded, full) or no connection: nothing new shows.
    @Test func aKeyThatDoesNotJoinShowsNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aKeyThatDoesNotJoinShowsNothing") }

        for answer in [Activation.locked, .offline] {
            var s = mainMenu()
            let below = s.stack
            opened(&s)
            send(&s, .activation(answer, request: s.activateRequest), now: 101)
            #expect(!s.activated && s.stack == below)
        }
    }

    /// During setup the Mac joins with nothing new on the screen.
    @Test func duringSetupItJoinsQuietly() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) duringSetupItJoinsQuietly") }

        var s = mainMenu()
        s.setupDone = false
        let below = s.stack
        opened(&s)
        send(&s, .activation(.active(), request: s.activateRequest), now: 101)
        #expect(s.activated && s.stack == below)
    }

    /// A signed-out Mac: the link asks to join it again. The sign-out the server did not hear
    /// yet goes first (Codex on #609); after its answer the key goes and the mark goes.
    @Test func theLinkEndsASignOutMark() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLinkEndsASignOutMark") }

        for ok in [true, false] {
            var s = mainMenu()
            s.signOutPending = true
            let fx = opened(&s)
            #expect(fx.contains(.signOutOfMyPod) && !fx.contains { if case .claimKey = $0 { true } else { false } })
            #expect(s.signOutPending && s.payKeyHeld == key)
            let answer = send(&s, .signedOutOfMyPod(ok: ok))
            #expect(answer.contains(.claimKey(key: key, request: s.activateRequest)))
            #expect(!s.signOutPending && s.payKeyHeld == nil)
            send(&s, .activation(.active(), request: s.activateRequest), now: 101)
            #expect(s.activated && s.top.screen == .pay)
        }
    }

    /// A sign-out call already on its way is not sent twice, so no second answer lands after
    /// the join.
    @Test func oneSignOutCallAtATime() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) oneSignOutCallAtATime") }

        var s = mainMenu()
        s.signOutPending = true
        s.signOutInFlight = true
        #expect(!opened(&s).contains(.signOutOfMyPod))
        #expect(!send(&s, .launch).contains(.signOutOfMyPod))
        send(&s, .signedOutOfMyPod(ok: true))
        #expect(!s.signOutInFlight && s.activateRequest == s.payKeyAsked)
    }

    /// The store sends the key to the activator; its answer comes back.
    @MainActor @Test func theStoreClaimsTheKey() async {
        var state = mainMenu()
        state.beta = launch
        state.activated = false
        let env = Dependencies(now: { 100 }, random: { _ in 0 })
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: state, env: env, activator: FakeActivator(page: nil))
        store.send(.openKey(key))
        var tries = 0
        while tries < 200, !store.state.activated {
            tries += 1
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(store.state.activated && store.state.top.screen == .pay && store.state.payStep == .joined)
    }
}
