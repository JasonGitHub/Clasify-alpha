import Testing
@testable import ClasifyCore

/// CLA-316 (Jason, build 88): "when its dark and i touch menu, it goes back one level". The
/// wheel sends its press from SwiftUI's drag end, which comes after UIKit's lift. CLA-461: a touch
/// that began in the dark does nothing, however late its press comes and also when the hold switch
/// lit the screen in the meantime. Only the switch works.
struct WakeGateTests {
    /// A touch in the dark: down at 10.0, up at 10.2.
    func dark() -> WakeGate {
        var gate = WakeGate()
        gate.touchBegan(dark: true)
        gate.lifted(at: 10.2)
        return gate
    }

    @Test func aPressThatArrivesAfterTheDarkLiftDoesNothing() {
        // Lit now; the press of the same touch comes 30 ms after the lift.
        #expect(dark().drops(.menu, dark: false, at: 10.23))
    }

    @Test func aPressWhileTheDarkTouchIsDownDoesNothing() {
        var gate = WakeGate()
        gate.touchBegan(dark: true)
        #expect(gate.drops(.holdHome, dark: false, at: 10.9))  // still down
        #expect(gate.drops(.inputUsed(.wheelDrag), dark: true, at: 10.9))  // a dead turn is not counted
    }

    @Test func theNextTouchOnTheLitScreenWorks() {
        var gate = dark()
        gate.touchBegan(dark: false)  // a quick second tap, 100 ms after the lift
        #expect(!gate.drops(.menu, dark: false, at: 10.3))
        gate.lifted(at: 10.4)
        #expect(!gate.drops(.menu, dark: false, at: 10.42))
    }

    @Test func theGateOpensOneSecondAfterTheLiftWithNoTouch() {
        let gate = dark()
        #expect(gate.holds(at: 11.19) && !gate.holds(at: 11.2))
        #expect(!gate.drops(.menu, dark: false, at: 11.2))
    }

    @Test func leavingTheAppOpensTheGate() {
        var gate = dark()
        gate.left()
        #expect(!gate.drops(.menu, dark: false, at: 10.3))
    }

    @Test func anInputWithNoTouchInTheDarkDoesNothing() {
        let gate = WakeGate()
        #expect(gate.drops(.select, dark: true, at: 5))
        #expect(!gate.drops(.tick, dark: true, at: 5) && !gate.drops(.screenShape(.wide), dark: true, at: 5))  // not a person's input
    }

    /// The switch's own actions pass in a touch that began in the dark, before and after the light.
    @Test func theSwitchAlwaysPasses() {
        for (gate, at) in [(dark(), 10.21), (WakeGate(), 5)] {
            for isDark in [true, false] {
                #expect(!gate.drops(.wake, dark: isDark, at: at) && !gate.drops(.setHold(false), dark: isDark, at: at))
            }
        }
    }

    /// Codex on #1605: hold goes off in the dark with the phone on its side, and iOS turns the window
    /// at once. The window's new shape is no part of the touch, so it passes, or the front would stay
    /// upright in a wide window (`PhoneDevice.shape` sends each size once).
    @Test func theWindowsShapePassesDuringADarkTouch() {
        var down = WakeGate()
        down.touchBegan(dark: true)
        for (gate, at) in [(down, 10.1), (dark(), 10.21)] {
            #expect(!gate.drops(.screenShape(.wide), dark: false, at: at) && !gate.drops(.screenShape(.wide), dark: true, at: at))
        }
    }
}
