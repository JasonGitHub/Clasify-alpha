import Testing
@testable import ClasifyCore

/// CLA-316 (Jason, build 88): "when its dark and i touch menu, it goes back one level". The
/// wheel sends its press from SwiftUI's drag end, which comes after UIKit's lift. The touch
/// that lights the dark screen must do nothing else, however late its press comes.
struct WakeGateTests {
    /// The waking touch: down on the dark screen at 10.0, up at 10.2.
    func woken() -> WakeGate {
        var gate = WakeGate()
        let lights = gate.touchBegan(dark: true)
        #expect(lights)
        gate.lifted(at: 10.2)
        return gate
    }

    @Test func aPressThatArrivesAfterTheWakingLiftDoesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPressThatArrivesAfterTheWakingLiftDoesNothing") }

        let gate = woken()
        // The screen is lit now; the press of the same touch comes 30 ms after the lift.
        #expect(gate.verdict(userInput: true, dark: false, at: 10.23) == .drop)
    }

    @Test func aPressWhileTheWakingTouchIsDownDoesNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPressWhileTheWakingTouchIsDownDoesNothing") }

        var gate = WakeGate()
        _ = gate.touchBegan(dark: true)
        #expect(gate.verdict(userInput: true, dark: false, at: 10.9) == .drop)  // a hold, still down
    }

    @Test func theNextTouchAfterAWakeWorks() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theNextTouchAfterAWakeWorks") }

        var gate = woken()
        let lights = gate.touchBegan(dark: false)  // a quick second tap, 100 ms after the lift
        #expect(!lights)
        #expect(gate.verdict(userInput: true, dark: false, at: 10.3) == .pass)
    }

    @Test func theGateOpensOneSecondAfterTheLiftWithNoTouch() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theGateOpensOneSecondAfterTheLiftWithNoTouch") }

        let gate = woken()
        #expect(gate.holds(at: 11.19))
        #expect(!gate.holds(at: 11.2))
        #expect(gate.verdict(userInput: true, dark: false, at: 11.2) == .pass)
    }

    @Test func leavingTheAppOpensTheGate() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) leavingTheAppOpensTheGate") }

        var gate = woken()
        gate.left()
        #expect(gate.verdict(userInput: true, dark: false, at: 10.3) == .pass)
    }

    @Test func anInputWithNoTouchOnTheDarkScreenOnlyLights() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anInputWithNoTouchOnTheDarkScreenOnlyLights") }

        let gate = WakeGate()
        #expect(gate.verdict(userInput: true, dark: true, at: 5) == .wake)
        #expect(gate.verdict(userInput: false, dark: true, at: 5) == .pass)  // a tick or a player event
    }

    @Test func aTouchOnTheLitScreenIsNeverHeld() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aTouchOnTheLitScreenIsNeverHeld") }

        var gate = WakeGate()
        let lights = gate.touchBegan(dark: false)
        #expect(!lights)
        #expect(gate.verdict(userInput: true, dark: false, at: 1) == .pass)
        gate.lifted(at: 1.1)
        #expect(gate.verdict(userInput: true, dark: false, at: 1.12) == .pass)
    }
}
