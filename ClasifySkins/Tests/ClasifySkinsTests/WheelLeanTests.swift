import CoreGraphics
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-249: the iPhone wheel's tilt and press spot grow with k, the finger's distance from the
/// middle over the wheel's radius.
@Suite(.timed) @MainActor struct WheelLeanTests {
    let side: CGFloat = 308
    var r: CGFloat { side / 2 }

    func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.0001 }

    @Test func aPressTipsTowardTheFingerBy3Point1TimesK() {
        let rim = ClickWheel.Lean.press(at: CGPoint(x: side, y: r), size: side)
        #expect(near(rim.degrees, 3.1) && near(Double(rim.dx), 1) && near(Double(rim.dy), 0))
        #expect(rim.scale == ClickWheel.Flat.pressScale && rim.press == 1 && rim.turn == 0)

        let half = ClickWheel.Lean.press(at: CGPoint(x: r, y: r / 2), size: side)  // k = 0.5, up
        #expect(near(half.degrees, 1.55) && near(Double(half.dy), -1) && near(Double(half.reach), 0.5))

        let d = r * 0.6 / 2.0.squareRoot()  // k = 0.6 on the lower left diagonal
        let diagonal = ClickWheel.Lean.press(at: CGPoint(x: r - d, y: r + d), size: side)
        #expect(near(diagonal.degrees, 3.1 * 0.6))
        #expect(near(Double(diagonal.dx), -1 / 2.0.squareRoot()) && near(Double(diagonal.dy), 1 / 2.0.squareRoot()))
    }

    @Test func kStopsAtTheRimAndTheMiddleDoesNotTip() {
        let outside = ClickWheel.Lean.press(at: CGPoint(x: side + 40, y: r), size: side)
        #expect(near(outside.degrees, 3.1) && outside.reach == 1)
        let middle = ClickWheel.Lean.press(at: CGPoint(x: r, y: r), size: side)
        #expect(middle.degrees == 0 && middle.dx == 0 && middle.dy == 0)
    }

    @Test func aTurnTipsBy2Point6TimesK() {
        let turn = ClickWheel.Lean.turn(at: CGPoint(x: r, y: r + r * 0.8), size: side)
        #expect(near(turn.degrees, 2.6 * 0.8) && near(Double(turn.dy), 1) && turn.turn == 1 && turn.press == 0)
        #expect(turn.scale == 1)
    }

    @Test func thePressSpotSitsOnTheFingerAt46PercentTimesK() {
        let rim = ClickWheel.Lean.press(at: CGPoint(x: side, y: r), size: side)
        #expect(near(Double(rim.pressSpot.x), 0.96) && near(Double(rim.pressSpot.y), 0.5))
        let half = ClickWheel.Lean.press(at: CGPoint(x: r, y: r / 2), size: side)
        #expect(near(Double(half.pressSpot.x), 0.5) && near(Double(half.pressSpot.y), 0.5 - 0.23))
        #expect(ClickWheel.Flat.pressSpot.opacity == 0.40 && ClickWheel.Flat.pressSpot.end == 0.58)
    }

    @Test func theTurnDipStaysAt42Percent() {
        let turn = ClickWheel.Lean.turn(at: CGPoint(x: r, y: r / 2), size: side)
        #expect(near(Double(turn.turnSpot.y), 0.5 - 0.42) && near(Double(turn.turnSpot.x), 0.5))
    }

    @Test func theRestKeepsTheSideAndDropsTheTilt() {
        let rest = ClickWheel.Lean.press(at: CGPoint(x: side, y: r), size: side).rest
        #expect(rest.degrees == 0 && rest.press == 0 && rest.scale == 1 && near(Double(rest.dx), 1))
    }

    /// CLA-249: one firm tap per touch. UIKit's touch-down and the drag's first event both ask;
    /// the first that comes on the ring or the center gives it, the rest of the touch does not.
    @Test func theFirmTapComesOncePerTouchAndOnlyOnTheWheel() {
        #expect(ClickWheel.feelsDown(.next, felt: false))
        #expect(ClickWheel.feelsDown(.center, felt: false))
        #expect(!ClickWheel.feelsDown(.next, felt: true))  // given at touch-down already
        #expect(!ClickWheel.feelsDown(.center, felt: true))
        #expect(!ClickWheel.feelsDown(nil, felt: false))  // outside the wheel
    }

    /// CLA-252: the taps of one touch, from the same rules the wheel uses: the firm tap at the
    /// touch, the lighter tap at the real lift, press or turn. `lifts` counts the lift calls
    /// (UIKit's lift and the drag's end both ask).
    func taps(start: ClickWheel.Zone?, lifts: Int = 2) -> [String] {
        var taps: [String] = [], given = false
        let felt = ClickWheel.feelsDown(start, felt: false)
        if felt { taps.append("down") }
        for _ in 0..<lifts where ClickWheel.upAtLift(felt: felt, given: given) {
            given = true
            taps.append("up")
        }
        return taps
    }

    @Test func everyTouchWithAFirmTapGivesOneLighterTapAtTheLift() {
        // A press only: down, then up at the lift.
        #expect(taps(start: .next) == ["down", "up"])
        #expect(taps(start: .center) == ["down", "up"])
        // A press, then a turn: the same; nothing is decided by the turn (no tap at its start).
        #expect(taps(start: .play) == ["down", "up"])
        // Only the drag's end came (no UIKit lift): still one up.
        #expect(taps(start: .menu, lifts: 1) == ["down", "up"])
        // A touch with no firm tap (it started outside the wheel): no up.
        #expect(taps(start: nil).isEmpty)
        #expect(!ClickWheel.upAtLift(felt: false, given: false))
        #expect(!ClickWheel.upAtLift(felt: true, given: true))  // once per touch
    }
}
