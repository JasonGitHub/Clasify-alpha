import Testing
@testable import ClasifyCore

/// CLA-364: the iPhone asks for 120 Hz only while a large move runs (a screen move, or the
/// Cover Flow strip while it glides), and lets it go at the move's end.
@Suite struct FrameRateRequestTests {
    @Test func thePhoneHasTheSwitchAndTheMacDoesNot() {
        #expect(Features(.phone).fastFrames && !Features(.mac).fastFrames && !Features(.macStore).fastFrames)
        #expect((FrameRateRequest.minimum, FrameRateRequest.maximum, FrameRateRequest.preferred) == (80, 120, 120))
    }

    @Test func aMoveAsksFromItsStartToItsEnd() {
        var r = FrameRateRequest(enabled: true)
        #expect(!r.wanted(at: 10, gliding: false))  // at rest: nothing asked
        r.moveBegan(seq: 1, length: 0.3, at: 10)
        #expect(r.wanted(at: 10, gliding: false))
        #expect(r.tick(at: 10.1, period: 1.0 / 120, gliding: false))
        #expect(r.tick(at: 10.2, period: 1.0 / 120, gliding: false))
        let report = r.moveEnded(seq: 1)
        #expect(report?.asked == .yes && report.map { abs(($0.period ?? 0) - 1.0 / 120) < 1e-9 } == true)
        #expect(!r.wanted(at: 10.31, gliding: false))
        #expect(!r.tick(at: 10.31, period: 1.0 / 120, gliding: false))  // the link stops
    }

    @Test func aCancelledMoveHandsTheRequestToTheNewOne() {
        var r = FrameRateRequest(enabled: true)
        r.moveBegan(seq: 1, length: 0.3, at: 10)
        // A new move: `MoveProbe` ends the old one first, then begins the new one.
        #expect(r.moveEnded(seq: 1)?.asked == .yes)
        r.moveBegan(seq: 2, length: 0.3, at: 10.1)
        #expect(r.wanted(at: 10.15, gliding: false))
        // The old move's late end changes nothing.
        #expect(r.moveEnded(seq: 1) == nil)
        #expect(r.wanted(at: 10.2, gliding: false))
        #expect(r.moveEnded(seq: 2)?.asked == .yes)
        #expect(!r.wanted(at: 10.4, gliding: false))
    }

    @Test func theMedianPeriodShowsWhatTheScreenGave() {
        var r = FrameRateRequest(enabled: true)
        r.moveBegan(seq: 3, length: 0.3, at: 0)
        for (i, p) in [1.0 / 60, 1.0 / 60, 1.0 / 60, 1.0 / 120, 1.0 / 60].enumerated() {
            _ = r.tick(at: Double(i) * 0.02, period: p, gliding: false)
        }
        #expect(r.moveEnded(seq: 3) == .init(asked: .yes, period: 1.0 / 60))
        r.moveBegan(seq: 4, length: 0.3, at: 1)
        #expect(r.moveEnded(seq: 4) == .init(asked: .yes, period: nil))  // no tick yet
    }

    @Test func theCapLetsGoOfAMoveThatNeverEnds() {
        var r = FrameRateRequest(enabled: true)
        r.moveBegan(seq: 1, length: 0.4, at: 10)
        #expect(r.tick(at: 10.69, period: 1.0 / 120, gliding: false))
        #expect(!r.tick(at: 10.71, period: 1.0 / 120, gliding: false))  // 0.4 + 0.3
        #expect(!r.wanted(at: 10.71, gliding: false))
        #expect(r.moveEnded(seq: 1)?.asked == .capHit)
        // A long move: never more than 1.5 s.
        r.moveBegan(seq: 2, length: 3, at: 20)
        #expect(r.tick(at: 21.49, period: 1.0 / 120, gliding: false))
        #expect(!r.tick(at: 21.51, period: 1.0 / 120, gliding: false))
        #expect(r.moveEnded(seq: 2)?.asked == .capHit)
    }

    @Test func theGlideAsksWhileItGlidesWithNoCap() {
        var r = FrameRateRequest(enabled: true)
        #expect(r.wanted(at: 5, gliding: true))
        #expect(r.tick(at: 9, period: 1.0 / 120, gliding: true))  // a coast past 1.5 s goes on
        #expect(!r.tick(at: 9.1, period: 1.0 / 120, gliding: false))
        #expect(r.glideAsked == .yes)
    }

    @Test func aMoveAndAGlideTogetherEndWhenBothEnd() {
        var r = FrameRateRequest(enabled: true)
        r.moveBegan(seq: 1, length: 0.3, at: 0)
        #expect(r.tick(at: 0.1, period: 1.0 / 120, gliding: true))
        _ = r.moveEnded(seq: 1)
        #expect(r.tick(at: 0.4, period: 1.0 / 120, gliding: true))  // the glide still runs
        #expect(!r.tick(at: 0.5, period: 1.0 / 120, gliding: false))
        r.moveBegan(seq: 2, length: 0.3, at: 1)
        #expect(r.tick(at: 1.1, period: 1.0 / 120, gliding: false))  // the glide ended, the move runs
    }

    @Test func leavingTheFrontOrTheDarkScreenClearsAll() {
        var r = FrameRateRequest(enabled: true)
        r.moveBegan(seq: 1, length: 0.3, at: 0)
        r.clear()
        #expect(!r.wanted(at: 0.1, gliding: false))
        #expect(r.moveEnded(seq: 1) == nil)  // its end after that changes nothing
    }

    @Test func withTheSwitchOffNothingIsAsked() {
        var r = FrameRateRequest(enabled: false)
        r.moveBegan(seq: 1, length: 0.3, at: 0)
        #expect(!r.wanted(at: 0.1, gliding: false) && !r.wanted(at: 0.1, gliding: true))
        #expect(!r.tick(at: 0.1, period: 1.0 / 60, gliding: true))
        #expect(r.moveEnded(seq: 1) == .init(asked: .switchOff, period: nil))
        #expect(r.glideAsked == .switchOff)
    }

    @Test func theMoveLineTellsWhatWasAskedAndSeen() {
        let times = (0..<27).map { 10 + Double($0) / 120 }
        #expect(MoveFrames.line("push", times: times, screenMax: 120, lowPower: false,
                                request: .init(asked: .yes, period: 1.0 / 120))
            == "move push: 217 ms, 27 frames, 120 fps, longest gap 8 ms, screen max 120, low power no, asked 120 yes, display 8.3 ms")
        #expect(MoveFrames.line("flip", times: [], screenMax: 60, lowPower: true,
                                request: .init(asked: .switchOff, period: nil))
            == "move flip: 0 ms, 0 frames, - fps, longest gap - ms, screen max 60, low power yes, asked 120 no (switch off), display - ms")
        #expect(MoveFrames.line("pop", times: [0, 1.0 / 60], screenMax: 120, lowPower: false,
                                request: .init(asked: .capHit, period: 1.0 / 60))
            == "move pop: 17 ms, 2 frames, 60 fps, longest gap 17 ms, screen max 120, low power no, asked 120 yes, cap hit, display 16.7 ms")
    }
}
