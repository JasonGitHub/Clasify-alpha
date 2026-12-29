import ClasifyCore
import Foundation
import Testing

@testable import ClasifySkins

/// CLA-414: on the iPhone the wheel's inputs reach the store just after the touch event, in the
/// drag's own order: a press or a lift never comes before a step of the same touch.
@Suite @MainActor struct WheelAfterTouchTests {
    @MainActor final class Got { var actions: [Action] = [], ages: [Double] = [] }

    /// One event with a turn of 3 steps, the lift and a press: nothing goes out inside the event.
    @Test func aTurnThenAPressInOneEventKeepTheirOrder() {
        let got = Got()
        let sent: [Action] = [.wheelThumb(.moved), .wheel(1), .wheel(1), .wheel(1), .wheelThumb(.lifted), .select]
        for action in sent { ClickWheel.afterTouch(action) { got.actions.append($0) } }
        #expect(got.actions.isEmpty)
        Self.runLoopPass()
        #expect(got.actions == sent)
    }

    /// A follow's end comes after its last angle and before the next event's step.
    @Test func aFollowEndsBeforeTheNextEventsSteps() {
        let got = Got()
        for action in [Action.wheelFollow(turned: 10), .wheelFollow(turned: 30), .wheelFollowEnd] {
            ClickWheel.afterTouch(action) { got.actions.append($0) }
        }
        ClickWheel.afterTouch(.wheel(-1)) { got.actions.append($0) }  // a second event, before the first one's inputs ran
        Self.runLoopPass()
        #expect(got.actions == [.wheelFollow(turned: 10), .wheelFollow(turned: 30), .wheelFollowEnd, .wheel(-1)])
    }

    /// Cover Flow follows the thumb in the touch event itself, and so does the Mac's wheel.
    @Test func onlyThePhonesOtherScreensWaitForTheEventsEnd() {
        #expect(ClickWheel.sendsAfterTouch(phone: true, follows: false))
        #expect(!ClickWheel.sendsAfterTouch(phone: true, follows: true))
        #expect(!ClickWheel.sendsAfterTouch(phone: false, follows: false))
    }

    /// The store learns how long the input waited.
    @Test func anInputThatWaitedKeepsItsOwnTime() {
        let got = Got()
        ClickWheel.afterTouch(.wheel(1)) { _ in got.ages.append(InputAge.seconds) }
        Thread.sleep(forTimeInterval: 0.02)
        Self.runLoopPass()
        #expect(got.ages.count == 1 && got.ages.allSatisfy { (0.02..<5).contains($0) })
        #expect(InputAge.seconds == 0)
    }

    /// One pass of the main run loop, as after a touch event.
    private static func runLoopPass() { CFRunLoopRunInMode(.defaultMode, 0, false) }
}
