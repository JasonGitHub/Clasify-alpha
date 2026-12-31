import CoreGraphics
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-249: the iPhone wheel's tilt and press spot grow with k, the finger's distance from the
/// middle over the wheel's radius.
@Suite @MainActor struct WheelLeanTests {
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

    /// Wheel band (12-18): the turn shade sits clamp(0.5 x reach, .30, .42) of the wheel's width
    /// out, toward the finger: .42 near the rim, between at mid ring, .30 near the center button.
    @Test func theTurnShadeSitsInABand() {
        let rim = ClickWheel.Lean.turn(at: CGPoint(x: r, y: r - r * 0.95), size: side)  // k .95: .42
        #expect(near(Double(rim.turnSpot.y), 0.5 - 0.42) && near(Double(rim.turnSpot.x), 0.5))
        let mid = ClickWheel.Lean.turn(at: CGPoint(x: r + r * 0.7, y: r), size: side)  // k .7: .35
        #expect(near(Double(mid.turnSpot.x), 0.5 + 0.35) && near(Double(mid.band), 0.35))
        let inner = ClickWheel.Lean.turn(at: CGPoint(x: r, y: r + r * 0.45), size: side)  // k .45: .30
        #expect(near(Double(inner.turnSpot.y), 0.5 + 0.30))
        #expect(near(Double(ClickWheel.TurnBand.target(reach: 0.1)), 0.30) && near(Double(ClickWheel.TurnBand.target(reach: 1)), 0.42))
    }

    /// The distance eases with a 70 ms time constant; a turn starts at the finger's distance.
    @Test func theBandDistanceEasesIn70ms() {
        #expect(near(Double(ClickWheel.TurnBand.next(nil, reach: 0.7, dt: 0)), 0.35))  // no slide in from .42
        let eased = ClickWheel.TurnBand.next(0.42, reach: 0.6, dt: 0.07)  // target .30
        #expect(near(Double(eased), 0.30 + 0.12 * exp(-1)))
        #expect(near(Double(ClickWheel.TurnBand.next(0.42, reach: 0.6, dt: 0)), 0.42))
        #expect(abs(Double(ClickWheel.TurnBand.next(0.42, reach: 0.6, dt: 1)) - 0.30) < 1e-4)
    }

    /// The shade follows the finger around the wheel in the same frame: a fast turn (170 degrees
    /// a second, an event every 8.3 ms at 120 Hz) through the wheel's own steps, with no
    /// animation while the turn goes on, so the shade's angle is the finger's at every event.
    /// Today: `Flat.follow`, a linear 80 ms animation started again on each event, so the shade
    /// trailed by about 7 to 12 degrees at that speed (code reading: ~40 ms if SwiftUI adds the
    /// restarted animations, ~72 ms if each restarts from where the last one is).
    @Test func theShadeFollowsTheFingerInTheSameFrame() {
        #expect(ClickWheel.turnAnimation(turning: true) == nil)
        #expect(ClickWheel.turnAnimation(turning: false) == ClickWheel.Flat.down)  // the press becomes a turn
        var band: CGFloat?, worst = 0.0
        for i in 0..<60 {
            let a = Double(i) * 170 * (1 / 120.0) * .pi / 180, k: CGFloat = 0.75
            let finger = CGPoint(x: r + r * k * CGFloat(cos(a)), y: r + r * k * CGFloat(sin(a)))
            let b = ClickWheel.TurnBand.next(band, reach: k, dt: 1 / 120.0)
            band = b
            let lean = ClickWheel.Lean.turn(at: finger, size: side, band: b)
            let shade = atan2(Double(lean.turnSpot.y) - 0.5, Double(lean.turnSpot.x) - 0.5)
            var gap = abs(shade - atan2(Double(finger.y - r), Double(finger.x - r))) * 180 / .pi
            if gap > 180 { gap = 360 - gap }
            worst = max(worst, gap)
        }
        #expect(worst < 0.01, "the shade trails by \(worst) degrees")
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
        // CLA-461: with hold on a press gives it, a turn does not.
        #expect(ClickWheel.upAtLift(felt: true, given: false, held: true))
        #expect(!ClickWheel.upAtLift(felt: true, given: false, held: true, turned: true))
        #expect(ClickWheel.upAtLift(felt: true, given: false, turned: true))
    }
}
