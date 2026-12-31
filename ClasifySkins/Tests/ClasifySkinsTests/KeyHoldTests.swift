import ClasifyCore
import Testing

@testable import ClasifySkins

/// One hold for every wheel key (Jason 08:12 JST 12-14). A key held `ClickWheel.keyHoldTime`
/// sends its `holdAction` once, while the finger is down; the lift after it sends nothing. MENU
/// always holds (CLA-278); the center only where `AppState.centerHoldAdds` (#809). The same
/// value runs the iPhone's touch and the Mac's mouse press.
@Suite struct KeyHoldTests {
    static let menuOnly = ClickWheel.holdKeys(center: false), both = ClickWheel.holdKeys(center: true)

    /// `due` at each time in turn (mutating calls stay out of `#expect`).
    func dues(_ h: inout KeyHold, _ times: [Double]) -> [ClickWheel.Zone?] { times.map { h.due(at: $0) } }

    @Test func theTimeIsOneNamedConstantAndEachKeyHasItsAction() {
        #expect(ClickWheel.keyHoldTime == 0.8)
        #expect(Self.menuOnly == [.menu] && Self.both == [.menu, .center])
        #expect(ClickWheel.Zone.menu.holdAction == .holdHome && ClickWheel.Zone.center.holdAction == .holdCenter)
        #expect(ClickWheel.holdKeys(center: true, held: true).isEmpty)  // CLA-461: the hold switch is on
        #expect(ClickWheel.Zone.play.holdAction == nil && ClickWheel.Zone.next.holdAction == nil && ClickWheel.Zone.prev.holdAction == nil)
    }

    @Test func itFiresAt0_8SecondsOnceAndTheLiftAfterItIsSilent() {
        for key in [ClickWheel.Zone.menu, .center] {
            var h = KeyHold()
            h.down(on: key, at: 10, keys: Self.both)
            h.move(to: key, moved: key == .menu ? 3 : 0)  // a small slide stays a hold
            let fired = dues(&h, [10.7, 10.8, 11.5])  // too early, at the time, not again
            #expect(fired == [nil, key, nil], "\(key)")
            let silent = h.lift()
            #expect(silent, "\(key)")  // the lift sends no press
            #expect(h == KeyHold())  // the next touch starts clean
        }
    }

    @Test func aShortPressIsAsBefore() {
        var h = KeyHold()
        h.down(on: .menu, at: 10, keys: Self.menuOnly)
        h.release()  // the iPhone's UIKit lift at 0.3 s
        let late = h.due(at: 10.8)  // a late timer does nothing
        let silent = h.lift()  // the drag's end sends MENU, as today
        #expect(late == nil && !silent)
        var m = KeyHold()  // the Mac: the mouse lifts before the time, with no UIKit lift
        m.down(on: .center, at: 10, keys: Self.both)
        let macSilent = m.lift()
        let macLate = m.due(at: 10.8)
        #expect(!macSilent && macLate == nil)
    }

    @Test func aTurnOrLeavingTheKeyCancelsIt() {
        var h = KeyHold()
        h.down(on: .menu, at: 10, keys: Self.both)
        h.move(to: .menu, moved: ClickWheel.clickSlop + 1)  // the press became a turn
        let turned = h.due(at: 10.8), turnedSilent = h.lift()
        #expect(turned == nil && !turnedSilent)
        h.down(on: .menu, at: 20, keys: Self.both)
        h.move(to: .next, moved: 2)  // slid off MENU
        let slid = h.due(at: 20.8)
        #expect(slid == nil)
        h.down(on: .menu, at: 30, keys: Self.both)
        h.move(to: nil, moved: 0)  // the iPhone wheel's turn look started
        let looked = h.due(at: 30.8)
        #expect(looked == nil)
        h.down(on: .center, at: 40, keys: Self.both)
        h.move(to: .play, moved: 0)  // slid off the center onto the ring
        let offCenter = h.due(at: 40.8)
        #expect(offCenter == nil)
    }

    /// The center holds only where the state says so; elsewhere it is a button only, as before.
    @Test func theCenterHoldsOnlyWhenAsked() {
        var h = KeyHold()
        h.down(on: .center, at: 10, keys: Self.menuOnly)
        let due = h.due(at: 12), silent = h.lift()
        #expect(due == nil && !silent)  // the lift sends Select, as today
    }

    @Test func otherKeysNeverHold() {
        for key in [ClickWheel.Zone.prev, .next, .play] {
            var h = KeyHold()
            h.down(on: key, at: 10, keys: Self.both)
            let due = h.due(at: 12), silent = h.lift()
            #expect(due == nil && !silent, "\(key)")
        }
    }

    /// A hold clicks as the press it replaces (the lift after it sends nothing).
    @MainActor @Test func aHoldClicksAsAPress() {
        for action in [Action.holdHome, .holdCenter] {
            #expect(!PocketSkin.repeats(action) && !PocketSkin.followsTap(action) && !PocketSkin.counts(action))
        }
    }
}
