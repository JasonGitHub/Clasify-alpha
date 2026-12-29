import Foundation
import Testing
@testable import ClasifyCore

/// #1486: the app shows the pay screen, the person clicks a link in the browser and comes back.
@Suite struct PaidComeBackTests {
    let base = PayJoinTests()

    /// "Join myPod" shows: coming to the front asks the server (5 s gap).
    @Test func theJoinScreenAsksOnComeBack() {
        var s = base.payScreen()
        #expect(base.checks(send(&s, .checkActivation, now: 106)) == 1)
    }
    /// "Finish in your browser." shows: coming to the front asks at once, also late in the wait.
    @Test func theWaitAsksOnComeBack() {
        var s = base.waiting()
        #expect(base.checks(send(&s, .checkActivation, now: 400)) == 1)
        let fx = send(&s, .activation(.active(), request: s.activateRequest), now: 400.2)
        #expect(s.payStep == .joined && fx.contains(.showWindow))
    }
    /// What a website buyer gets: the server says "locked" (it cannot tie the payment to this Mac),
    /// so the come-back changes nothing on the screen.
    @Test func lockedOnComeBackChangesNothing() {
        var s = base.payScreen()
        send(&s, .checkActivation, now: 106)
        send(&s, .activation(.locked, request: s.activateRequest), now: 106.2)
        #expect(s.top.screen == .pay && s.payStep == .join)
    }
    /// The Open myPod link with a key asks at once, also while a check is on its way.
    @Test func theKeyAsksAtOnce() {
        var s = base.waiting()
        send(&s, .checkActivation, now: 101)
        let key = String(repeating: "k", count: OpenLink.keyLength)
        let fx = send(&s, .openKey(key), now: 101.1)
        #expect(fx == [.claimKey(key: key, request: s.activateRequest)])
        send(&s, .activation(.active(), request: s.activateRequest), now: 101.4)
        #expect(s.payStep == .joined)
    }
    /// The plain `mypod://open` of today's paid mail holds no key: the app drops the link.
    @Test func theLinkWithNoKeyIsDropped() { #expect(OpenLink.key(from: URL(string: "mypod://open")!) == nil) }
    /// A Join press asks nothing by itself: the first check is 3 s later.
    @Test func aJoinPressAsksAfterThreeSeconds() {
        var s = base.payScreen()
        #expect(base.checks(send(&s, .select, now: 110)) == 0 && s.payCheckAt == 113)
    }
}
