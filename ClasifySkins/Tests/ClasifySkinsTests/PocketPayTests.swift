import AppKit
import ClasifyCore
import Testing
@testable import ClasifySkins

/// Paid flow, spec D: the pay screen's steps. The PNGs go to `SNAPSHOT_DIR` as `pocket-pay-*`.
@Suite @MainActor struct PocketPayTests {
    let shots = PocketSnapshotTests()
    let x = PocketSnapshotTests.screenLeft + 150  // the screen's middle
    let top = PocketSnapshotTests.screenTop

    func pay(_ step: PayStep) -> AppState {
        var s = sampleState()
        s.beta = BetaBuild(signed: 0, launch: true)
        s.stack = [Frame(screen: .main), Frame(screen: .pay)]
        s.payStep = step
        s.payOpenedAt = 100
        return s
    }

    func any(_ shot: PocketSnapshotTests.Snapshot, y: ClosedRange<Int>, x: ClosedRange<Int>? = nil, _ test: (Int, Int, Int) -> Bool) -> Bool {
        let xs = x ?? (self.x - 60)...(self.x + 60)
        return y.contains { py in xs.contains { px in let c = shot.rgb(px, py); return test(c.r, c.g, c.b) } }
    }

    @Test func thePayScreenSteps() throws {
        // The pill's lower half, under its words: 171 is its top, 25 its height.
        let pill = top + 171 + 20, hint = (top + 225 - 18)...(top + 225 - 9)
        let gray = { (r: Int, g: Int, b: Int) in (70...150).contains(r) && b >= r && b - r < 40 }
        // Join myPod: the box, the blue pill, and the hint 1.9 s after the screen opened.
        let join = try shots.render(pay(.join), "pay-join", time: 103)
        #expect(join.isBlue(x, pill) && join.isBlue(x - 55, pill) && !join.isBlue(x - 70, pill))
        #expect(any(join, y: (top + 60)...(top + 120)) { r, g, b in max(r, g, b) < 200 })  // the box's device
        #expect(any(join, y: hint, gray))
        let early = try shots.render(pay(.join), "pay-join-early", time: 101)
        #expect(!any(early, y: hint, gray))
        // The wait: no pill, the gray spinner and words, and Cancel.
        let wait = try shots.render(pay(.waiting), "pay-waiting", time: 103)
        #expect(!wait.isBlue(x, pill) && any(wait, y: (top + 171 + 6)...(top + 171 + 19), gray))
        // It's yours: the green circle, and no box.
        let joined = try shots.render(pay(.joined), "pay-joined", time: 103)
        #expect(any(joined, y: (top + 90)...(top + 130)) { r, g, b in g > r + 60 && g > b + 40 })
        #expect(!joined.isBlue(x, pill))
        // Three Macs and the failed page: no hint; the failed page keeps the pill.
        let macs = try shots.render(pay(.macs), "pay-macs", time: 103)
        #expect(!macs.isBlue(x, pill))
        let failed = try shots.render(pay(.failed), "pay-failed", time: 103)
        #expect(failed.isBlue(x, pill) && any(failed, y: (top + 225 - 16)...(top + 225 - 6), gray))
    }

    @Test func thePayWords() {
        var s = pay(.join)
        #expect(Labels.payWords(s) == .init(line: "Hope you enjoyed the music."))
        s.payStep = .waiting
        #expect(Labels.payWords(s) == .init(line: "Finish in your browser.", under: "Waiting for you", foot: "Cancel"))
        s.payStep = .joined
        #expect(Labels.payWords(s).line == "It’s yours." && Labels.payWords(s).under == "Thanks for joining us.")
        s.payStep = .macs
        #expect(Labels.payWords(s).line == "Three Macs already." && Labels.payWords(s).foot == "Cancel")
        s.payStep = .failed
        #expect(Labels.payWords(s).foot == "That didn’t work. Please try again in a moment.")
        #expect(Labels.message(for: Frame(screen: .pay), in: s) == nil && Labels.title(.pay, in: s) == "myPod")
        // A refund lock: the line asks to join again (Jason 17:25 JST 12-07).
        s.payStep = .join
        s.freeSongs = ["a", "locked.1", "locked.2"]
        #expect(Labels.payWords(s) == .init(line: "Join myPod again to keep listening."))
        s.payStep = .failed
        #expect(Labels.payWords(s).line == "Join myPod again to keep listening.")
    }

    /// Settings in a launch build: the last row is "Sign in" (not joined) or "Sign out" (joined),
    /// and Sign out asks first. The PNGs: `pocket-settings-sign-in`, `-sign-out`, `-confirm-sign-out`.
    @Test func settingsSignInAndSignOut() throws {
        var s = sampleState()
        s.beta = BetaBuild(signed: 0, launch: true)
        s.stack = [Frame(screen: .main), Frame(screen: .settings)]
        s.activated = false
        s.top.sel = s.rows(for: s.top).count - 1
        s.scrollUntil = 1
        #expect(s.rows(for: s.top).last == .signIn && Labels.row(.signIn, on: .settings, in: s).label == "Sign in")
        let signIn = try shots.render(s, "settings-sign-in")
        #expect(signIn.isBlue(100, PocketSnapshotTests.rowCenter(s.top.sel)))
        s.activated = true
        #expect(s.rows(for: s.top).last == .signOut && Labels.row(.signOut, on: .settings, in: s).label == "Sign out")
        let signOut = try shots.render(s, "settings-sign-out")
        #expect(signOut.isBlue(100, PocketSnapshotTests.rowCenter(s.top.sel)))
        s.stack.append(Frame(screen: .confirm))
        #expect(s.rows(for: s.top) == [.cancel, .confirmSignOut] && Labels.title(.confirm, in: s) == "Sign out?")
        #expect(Labels.row(.confirmSignOut, on: .confirm, in: s).label == "Sign out")
        let confirm = try shots.render(s, "confirm-sign-out")
        #expect(confirm.isBlue(100, PocketSnapshotTests.rowCenter(0)))  // Cancel first
    }

    @Test func thePayScreenAsksARefundedMacToJoinAgain() throws {
        var s = pay(.join)
        s.freeSongs = ["a", "locked.1", "locked.2"]
        let shot = try shots.render(s, "pay-join-again", time: 103)
        #expect(shot.isBlue(x, top + 171 + 20))
    }
}
