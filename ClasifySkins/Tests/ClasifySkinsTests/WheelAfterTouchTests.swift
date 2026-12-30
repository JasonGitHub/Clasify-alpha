import ClasifyCore
import Foundation
import Testing

@testable import ClasifySkins

/// CLA-414: on the iPhone the wheel's inputs reach the store just after the touch event, in the
/// drag's own order: a press or a lift never comes before a step of the same touch.
@Suite @MainActor struct WheelAfterTouchTests {
    @MainActor final class Got { var actions: [Action] = [], ages: [Double] = [] }

    /// One event with a turn of 3 steps, the lift and a press: nothing goes out inside the event.

    /// A follow's end comes after its last angle and before the next event's step.

    /// Cover Flow follows the thumb in the touch event itself, and so does the Mac's wheel.

    /// The store learns how long the input waited.

    /// One pass of the main run loop, as after a touch event.
    private static func runLoopPass() { CFRunLoopRunInMode(.defaultMode, 0, false) }
}
