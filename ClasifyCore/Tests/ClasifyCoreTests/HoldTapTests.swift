import Testing
@testable import ClasifyCore

/// CLA-466 (Jason's card "Tap move + words", 18:12 JST 01-01): two taps in a row on the hold switch
/// show how to use it.
@Suite struct HoldTapTests {
    static let off = "Slide the Hold switch to disable controls", on = "Slide the Hold switch to enable controls"

    func phone(hold: Bool = false) -> AppState {
        var s = mainMenu()
        s.platform = .phone
        s.hold = hold
        return s
    }

    @Test(arguments: [false, true]) func twoTapsInARowShowTheWordsFor1800ms(hold: Bool) {
        var s = phone(hold: hold)
        #expect(send(&s, .holdTap, now: 100).isEmpty)
        #expect(s.toast.isEmpty)
        #expect(send(&s, .holdTap, now: 102).isEmpty)
        #expect(s.toast == (hold ? Self.on : Self.off) && s.toastUntil == 103.8)
        #expect(s.hold == hold && s.lockedTouches == 0)
        send(&s, .tick, now: 103.8)
        #expect(!s.toast.isEmpty && s.tickDue(at: 103.9))
        send(&s, .tick, now: 103.9)
        #expect(s.toast.isEmpty)
    }

    @Test func aSecondTapAfterTwoSecondsIsTheFirstOfANewPair() {
        var s = phone()
        send(&s, .holdTap, now: 100)
        send(&s, .holdTap, now: 102.1)
        #expect(s.toast.isEmpty)
        send(&s, .holdTap, now: 104)
        #expect(s.toast == Self.off)
    }

    /// Jason 18:07 JST 01-01: after the words, a single tap shows nothing.
    @Test func afterTheWordsTheCountStartsAgain() {
        var s = phone()
        send(&s, .holdTap, now: 100)
        send(&s, .holdTap, now: 100.3)
        #expect(s.toastUntil == 102.1)
        send(&s, .holdTap, now: 100.6)
        #expect(s.toastUntil == 102.1)  // not shown again
        send(&s, .tick, now: 102.2)
        #expect(s.toast.isEmpty)
        send(&s, .holdTap, now: 110)
        #expect(s.toast.isEmpty)
        send(&s, .holdTap, now: 111)
        #expect(s.toast == Self.off)
    }

    @Test func aSlideTakesTheWordsAwayAndEndsTheCount() {
        var s = phone()
        send(&s, .holdTap, .holdTap, now: 100)
        #expect(s.toast == Self.off)
        #expect(send(&s, .holdSlide, now: 100.5).isEmpty)
        #expect(s.toast.isEmpty && s.toastUntil == 0 && !s.hold)
        send(&s, .holdTap, now: 101)
        send(&s, .holdSlide, now: 101.2)
        send(&s, .holdTap, now: 101.4)
        #expect(s.toast.isEmpty)
    }

    @Test func aSlideLeavesAnotherToast() {
        var s = phone()
        s.toast = "You’re offline right now"
        s.toastUntil = 101.8
        send(&s, .holdSlide, now: 100.5)
        #expect(s.toast == "You’re offline right now" && s.toastUntil == 101.8)
    }

    /// As every toast, the words wait for a first-time hint; a slide drops them there too.
    @Test func theWordsWaitForAHint() {
        var s = phone()
        s.setupDone = true
        s.signedIn = true
        s.hintsDone = []
        s.stack.append(Frame(screen: .playlists))
        send(&s, .tick, now: 99)
        #expect(s.hint == .menu)
        send(&s, .holdTap, .holdTap, now: 100)
        #expect(s.toast.isEmpty && s.heldToast == Self.off)
        send(&s, .holdSlide, now: 100.5)
        #expect(s.heldToast.isEmpty)
    }

    /// The touch in the dark lights the screen; its lift is then a tap as any other.
    @Test func theGatesLetTheSwitchThroughInTheDarkAndUnderHold() {
        var wake = WakeGate(), hold = HoldGate()
        wake.touchBegan(dark: true)
        hold.touchBegan()
        for action in [Action.holdTap, .holdSlide] {
            #expect(!wake.drops(action, dark: false, at: 1) && !wake.drops(action, dark: true, at: 1))
            #expect(hold.verdict(action, hold: true) == .pass)
            #expect(!action.isUserInput && HapticFeel.inputEvent(action, in: phone(), at: 1) == nil)
        }
    }

    @Test func theMacHasNoWords() {
        var mac = mainMenu()
        send(&mac, .holdTap, .holdTap, now: 100)
        #expect(mac.toast.isEmpty)
    }
}
