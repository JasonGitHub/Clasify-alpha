import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1491: while the big letter shows, the iPhone's wheel tells the store what the thumb does, and the
/// letter stays or goes by it. `LetterThumbTests` checks the store's part; this suite sends a pointer
/// round a real wheel in a real window and reads what the wheel sends. UIKit's touch and lift
/// (`TouchCatcher`) do not exist on the Mac, so the lift here is the gesture's end.
@MainActor @Suite(.serialized, .windowTurn) struct WheelThumbInputTests {
    static let side: CGFloat = 225

    @MainActor final class Rig {
        var sent: [Action] = []
        private(set) var window: NSWindow!

        init(letters: Bool) {
            let wheel = ClickWheel(
                input: { [weak self] in self?.sent.append($0) }, letters: letters, color: .black, catchesScroll: false,
                labelSpots: ClickWheel.labelSpots(size: WheelThumbInputTests.side), flat: .phone(color: .black), pressAreas: .quarters)
            window = TestWindow.open(size: CGSize(width: WheelThumbInputTests.side, height: WheelThumbInputTests.side), wheel.motionOn())
        }

        func close() { window.orderOut(nil); window.close() }

        /// A pointer event at `degrees` round the wheel (0 = right, clockwise), in the middle of the ring.
        func send(_ type: NSEvent.EventType, at degrees: Double) throws {
            let r = 0.72 * WheelThumbInputTests.side / 2, a = degrees * .pi / 180, mid = WheelThumbInputTests.side / 2
            let event = try #require(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: mid + r * cos(a), y: mid - r * sin(a)), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            window.sendEvent(event)
        }

        /// Down at 0, then through `angles` with `gap` seconds between, then up.
        func turn(_ angles: [Double], gap: Double) async throws {
            try send(.leftMouseDown, at: 0)
            try await BrightnessFadeTests.wait(gap)
            for angle in angles {
                try send(.leftMouseDragged, at: angle)
                try await BrightnessFadeTests.wait(gap)
            }
            try send(.leftMouseUp, at: angles.last ?? 0)
            try await BrightnessFadeTests.wait(0.1)
        }

        func count(_ action: Action) -> Int { sent.filter { $0 == action }.count }
    }

    /// A slow turn, 6 degrees each 0.1 s: each part of it keeps the letter, and the lift comes last and once.

    /// A thumb that rests with small shakes (3 degrees) is not a turn: the letter may go.

    /// With no letter on screen the wheel sends its steps only.
}
