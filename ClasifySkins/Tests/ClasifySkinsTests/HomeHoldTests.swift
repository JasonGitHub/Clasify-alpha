import ClasifyCore
import Testing

@testable import ClasifySkins

/// CLA-278 (Jason 01:34 JST 12-14, a pilot): MENU held `ClickWheel.holdHomeTime` on the wheel
/// sends `.holdHome` once, while the finger is down; the lift after it sends nothing. The same
/// value runs the iPhone's touch and the Mac's mouse press.
@Suite struct HomeHoldTests {
    /// `due` at each time in turn (mutating calls stay out of `#expect`).
    func dues(_ h: inout HomeHold, _ times: [Double]) -> [Bool] { times.map { h.due(at: $0) } }

    @Test func theTimeIsOneNamedConstant() {
        #expect(ClickWheel.holdHomeTime == 0.8)
    }

    @Test func itFiresAt0_8SecondsOnceAndTheLiftAfterItIsSilent() {
        var h = HomeHold()
        h.down(on: .menu, at: 10)
        h.move(to: .menu, moved: 3)  // a small slide stays a hold
        let fired = dues(&h, [10.7, 10.8, 11.5])  // too early, at the time, not again
        #expect(fired == [false, true, false])
        h.move(to: .menu, moved: 4)
        let silent = h.lift()
        #expect(silent)  // the lift sends no MENU
        #expect(h == HomeHold())  // the next touch starts clean
    }

    @Test func aShortPressIsAsBefore() {
        var h = HomeHold()
        h.down(on: .menu, at: 10)
        h.release()  // the iPhone's UIKit lift at 0.3 s
        let late = h.due(at: 10.8)  // a late timer does nothing
        let silent = h.lift()  // the drag's end sends MENU, as today
        #expect(!late && !silent)
        var m = HomeHold()  // the Mac: the mouse lifts before the time, with no UIKit lift
        m.down(on: .menu, at: 10)
        let macSilent = m.lift()
        let macLate = m.due(at: 10.8)
        #expect(!macSilent && !macLate)
    }

    @Test func aTurnOrLeavingMenuCancelsIt() {
        var h = HomeHold()
        h.down(on: .menu, at: 10)
        h.move(to: .menu, moved: ClickWheel.clickSlop + 1)  // the press became a turn
        let turned = h.due(at: 10.8), turnedSilent = h.lift()
        #expect(!turned && !turnedSilent)
        h.down(on: .menu, at: 20)
        h.move(to: .next, moved: 2)  // slid off MENU
        let slid = h.due(at: 20.8)
        #expect(!slid)
        h.down(on: .menu, at: 30)
        h.move(to: nil, moved: 0)  // the iPhone wheel's turn look started
        let looked = h.due(at: 30.8)
        #expect(!looked)
    }

    @Test func otherKeysNeverHold() {
        for key in [ClickWheel.Zone.prev, .next, .play, .center] {
            var h = HomeHold()
            h.down(on: key, at: 10)
            let due = h.due(at: 12), silent = h.lift()
            #expect(!due && !silent, "\(key)")
        }
    }

    /// The hold clicks as the MENU press it replaces (the lift after it sends nothing).
    @MainActor @Test func theHoldClicksAsAMenuPress() {
        #expect(!PocketSkin.repeats(.holdHome) && !PocketSkin.followsTap(.holdHome) && !PocketSkin.counts(.holdHome))
    }
}
