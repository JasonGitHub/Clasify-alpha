import Testing
import ClasifyCore
@testable import ClasifySkins

/// CLA-278 (Jason 01:34 JST 12-14, a pilot): MENU held `ClickWheel.holdHomeTime` on the wheel
/// sends `.holdHome` once, while the finger is down; the lift after it sends nothing. The same
/// value runs the iPhone's touch and the Mac's mouse press.
@Suite struct HomeHoldTests {
    @Test func theTimeIsOneNamedConstant() {
        #expect(ClickWheel.holdHomeTime == 0.8)
    }

    @Test func itFiresAt0_8SecondsOnceAndTheLiftAfterItIsSilent() {
        var h = HomeHold()
        h.down(on: .menu, at: 10)
        h.move(to: .menu, moved: 3)  // a small slide stays a hold
        #expect(!h.due(at: 10.7))  // too early
        #expect(h.due(at: 10.8))
        #expect(!h.due(at: 11.5))  // once
        h.move(to: .menu, moved: 4)
        #expect(h.lift())  // the lift sends no MENU
        #expect(h == HomeHold())  // the next touch starts clean
    }

    @Test func aShortPressIsAsBefore() {
        var h = HomeHold()
        h.down(on: .menu, at: 10)
        h.release()  // the iPhone's UIKit lift at 0.3 s
        #expect(!h.due(at: 10.8))  // a late timer does nothing
        #expect(!h.lift())  // the drag's end sends MENU, as today
        var m = HomeHold()  // the Mac: the mouse lifts before the time, with no UIKit lift
        m.down(on: .menu, at: 10)
        #expect(!m.lift())
        #expect(!m.due(at: 10.8))
    }

    @Test func aTurnOrLeavingMenuCancelsIt() {
        var h = HomeHold()
        h.down(on: .menu, at: 10)
        h.move(to: .menu, moved: ClickWheel.clickSlop + 1)  // the press became a turn
        #expect(!h.due(at: 10.8) && !h.lift())
        h.down(on: .menu, at: 20)
        h.move(to: .next, moved: 2)  // slid off MENU
        #expect(!h.due(at: 20.8))
        h.down(on: .menu, at: 30)
        h.move(to: nil, moved: 0)  // the iPhone wheel's turn look started
        #expect(!h.due(at: 30.8))
    }

    @Test func otherKeysNeverHold() {
        for key in [ClickWheel.Zone.prev, .next, .play, .center] {
            var h = HomeHold()
            h.down(on: key, at: 10)
            #expect(!h.due(at: 12) && !h.lift(), "\(key)")
        }
    }

    /// The hold clicks as the MENU press it replaces (the lift after it sends nothing).
    @Test func theHoldClicksAsAMenuPress() {
        #expect(!PocketSkin.repeats(.holdHome) && !PocketSkin.followsTap(.holdHome) && !PocketSkin.counts(.holdHome))
    }
}
