import Testing
@testable import ClasifyCore

/// CLA-364: the iPhone asks for 120 Hz only while a large move runs (a screen move, or the
/// Cover Flow strip while it glides), and lets it go at the move's end.
@Suite struct FrameRateRequestTests {
    @Test func thePhoneHasTheSwitchAndTheMacDoesNot() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) thePhoneHasTheSwitchAndTheMacDoesNot") }

        #expect(Features(.phone).fastFrames && !Features(.mac).fastFrames && !Features(.macStore).fastFrames)
        #expect((FrameRateRequest.minimum, FrameRateRequest.maximum, FrameRateRequest.preferred) == (80, 120, 120))
    }

    @Test func aMoveAsksFromItsStartToItsEnd() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aMoveAsksFromItsStartToItsEnd") }

        var r = FrameRateRequest(enabled: true)
        #expect(!r.wanted(at: 10, gliding: false))  // at rest: nothing asked
        r.moveBegan(seq: 1, length: 0.3, at: 10)
        #expect(r.wanted(at: 10, gliding: false))
        let v1 = r.tick(at: 10.1, period: 1.0 / 120, gliding: false)
        #expect(v1)
        let v2 = r.tick(at: 10.2, period: 1.0 / 120, gliding: false)
        #expect(v2)
        let report = r.moveEnded(seq: 1)
        #expect(report?.asked == .yes && report.map { abs(($0.period ?? 0) - 1.0 / 120) < 1e-9 } == true)
        #expect(!r.wanted(at: 10.31, gliding: false))
        let v3 = r.tick(at: 10.31, period: 1.0 / 120, gliding: false)
        #expect(!v3)  // the link stops
    }

    @Test func aCancelledMoveHandsTheRequestToTheNewOne() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCancelledMoveHandsTheRequestToTheNewOne") }

        var r = FrameRateRequest(enabled: true)
        r.moveBegan(seq: 1, length: 0.3, at: 10)
        // A new move: `MoveProbe` ends the old one first, then begins the new one.
        let v4 = r.moveEnded(seq: 1)
        #expect(v4?.asked == .yes)
        r.moveBegan(seq: 2, length: 0.3, at: 10.1)
        #expect(r.wanted(at: 10.15, gliding: false))
        // The old move's late end changes nothing.
        let v5 = r.moveEnded(seq: 1)
        #expect(v5 == nil)
        #expect(r.wanted(at: 10.2, gliding: false))
        let v6 = r.moveEnded(seq: 2)
        #expect(v6?.asked == .yes)
        #expect(!r.wanted(at: 10.4, gliding: false))
    }

    @Test func theMedianPeriodShowsWhatTheScreenGave() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMedianPeriodShowsWhatTheScreenGave") }

        var r = FrameRateRequest(enabled: true)
        r.moveBegan(seq: 3, length: 0.3, at: 0)
        for (i, p) in [1.0 / 60, 1.0 / 60, 1.0 / 60, 1.0 / 120, 1.0 / 60].enumerated() {
            _ = r.tick(at: Double(i) * 0.02, period: p, gliding: false)
        }
        let v7 = r.moveEnded(seq: 3)
        #expect(v7 == .init(asked: .yes, period: 1.0 / 60, ticks: 5, drawn: 0, drawnTimes: []))
        r.moveBegan(seq: 4, length: 0.3, at: 1)
        let v8 = r.moveEnded(seq: 4)
        #expect(v8 == .init(asked: .yes, period: nil, ticks: 0, drawn: 0, drawnTimes: []))  // no tick yet
    }

    @Test func theCapLetsGoOfAMoveThatNeverEnds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCapLetsGoOfAMoveThatNeverEnds") }

        var r = FrameRateRequest(enabled: true)
        r.moveBegan(seq: 1, length: 0.4, at: 10)
        let v9 = r.tick(at: 10.69, period: 1.0 / 120, gliding: false)
        #expect(v9)
        let v10 = r.tick(at: 10.71, period: 1.0 / 120, gliding: false)
        #expect(!v10)  // 0.4 + 0.3
        #expect(!r.wanted(at: 10.71, gliding: false))
        let v11 = r.moveEnded(seq: 1)
        #expect(v11?.asked == .capHit)
        // A long move: never more than 1.5 s.
        r.moveBegan(seq: 2, length: 3, at: 20)
        let v12 = r.tick(at: 21.49, period: 1.0 / 120, gliding: false)
        #expect(v12)
        let v13 = r.tick(at: 21.51, period: 1.0 / 120, gliding: false)
        #expect(!v13)
        let v14 = r.moveEnded(seq: 2)
        #expect(v14?.asked == .capHit)
    }

    @Test func theGlideAsksWhileItGlidesWithNoCap() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theGlideAsksWhileItGlidesWithNoCap") }

        var r = FrameRateRequest(enabled: true)
        #expect(r.wanted(at: 5, gliding: true))
        let v15 = r.tick(at: 9, period: 1.0 / 120, gliding: true)
        #expect(v15)  // a coast past 1.5 s goes on
        let v16 = r.tick(at: 9.1, period: 1.0 / 120, gliding: false)
        #expect(!v16)
        #expect(r.glideAsked == .yes)
    }

    @Test func aMoveAndAGlideTogetherEndWhenBothEnd() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aMoveAndAGlideTogetherEndWhenBothEnd") }

        var r = FrameRateRequest(enabled: true)
        r.moveBegan(seq: 1, length: 0.3, at: 0)
        let v17 = r.tick(at: 0.1, period: 1.0 / 120, gliding: true)
        #expect(v17)
        _ = r.moveEnded(seq: 1)
        let v18 = r.tick(at: 0.4, period: 1.0 / 120, gliding: true)
        #expect(v18)  // the glide still runs
        let v19 = r.tick(at: 0.5, period: 1.0 / 120, gliding: false)
        #expect(!v19)
        r.moveBegan(seq: 2, length: 0.3, at: 1)
        let v20 = r.tick(at: 1.1, period: 1.0 / 120, gliding: false)
        #expect(v20)  // the glide ended, the move runs
    }

    @Test func awayFromTheFrontOrDarkNothingIsAskedUntilBack() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) awayFromTheFrontOrDarkNothingIsAskedUntilBack") }

        var r = FrameRateRequest(enabled: true)
        r.moveBegan(seq: 1, length: 0.3, at: 0)
        r.setHeld(true)
        #expect(!r.wanted(at: 0.1, gliding: false) && !r.wanted(at: 0.1, gliding: true))
        let v1 = r.tick(at: 0.1, period: 1.0 / 120, gliding: true)
        #expect(!v1)
        let v2 = r.moveEnded(seq: 1)
        #expect(v2 == .init(asked: .held, period: nil, ticks: 0, drawn: 0, drawnTimes: []))
        // Codex on #977: a move that begins while held (Now Playing opening by itself behind
        // Control Center) asks nothing.
        r.moveBegan(seq: 2, length: 0.3, at: 1)
        #expect(!r.wanted(at: 1.1, gliding: false))
        let v3 = r.moveEnded(seq: 2)
        #expect(v3?.asked == .held)
        r.setHeld(false)
        r.moveBegan(seq: 3, length: 0.3, at: 2)
        #expect(r.wanted(at: 2.1, gliding: false))
        let v4 = r.moveEnded(seq: 3)
        #expect(v4?.asked == .yes)
    }

    @Test func withTheSwitchOffNothingIsAsked() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) withTheSwitchOffNothingIsAsked") }

        var r = FrameRateRequest(enabled: false)
        r.moveBegan(seq: 1, length: 0.3, at: 0)
        #expect(!r.wanted(at: 0.1, gliding: false) && !r.wanted(at: 0.1, gliding: true))
        let v22 = r.tick(at: 0.1, period: 1.0 / 60, gliding: true)
        #expect(!v22)
        let v23 = r.moveEnded(seq: 1)
        #expect(v23 == .init(asked: .switchOff, period: nil, ticks: 0, drawn: 0, drawnTimes: []))
        #expect(r.glideAsked == .switchOff)
    }

    @Test func theMoveLineTellsWhatWasAskedAndSeen() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMoveLineTellsWhatWasAskedAndSeen") }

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

    /// The glide line ends with what the glide asked; with no answer it is as before.
    @MainActor @Test func theGlideLineTellsWhatWasAsked() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theGlideLineTellsWhatWasAsked") }

        let probe = CoverFlowGlideProbe()
        probe.frame(at: 1, covers: 9)
        probe.frame(at: 1 + 1.0 / 60, covers: 9)
        let plain = probe.close() ?? ""
        #expect(!plain.contains("asked"))
        probe.asked = .yes
        probe.frame(at: 1, covers: 9)
        probe.frame(at: 1 + 1.0 / 60, covers: 9)
        #expect(probe.close() == plain + "; asked 120 yes")
        probe.asked = .switchOff
        probe.frame(at: 1, covers: 9)
        #expect(probe.close()?.hasSuffix("; asked 120 no (switch off)") == true)
    }

    /// The shared request starts the app's link at a move's start, only with the switch on.
    @MainActor @Test func aMoveStartsTheLinkOnlyWithTheSwitchOn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aMoveStartsTheLinkOnlyWithTheSwitchOn") }

        var clock = 10.0
        var starts = 0
        let on = FrameRateRequests(enabled: true, now: { clock })
        on.onMoveStart = { starts += 1 }
        on.moveBegan(seq: 1, length: 0.22)
        #expect(starts == 1 && on.request.wanted(at: clock, gliding: false))
        clock = 10.1
        #expect(on.tick(at: clock, period: 1.0 / 120, gliding: false))
        #expect(on.moveEnded(seq: 1) == .init(asked: .yes, period: 1.0 / 120, ticks: 1, drawn: 0, drawnTimes: []))
        let off = FrameRateRequests(enabled: false, now: { clock })
        off.onMoveStart = { starts += 1 }
        off.moveBegan(seq: 1, length: 0.22)
        #expect(starts == 1)
        #expect(off.moveEnded(seq: 1)?.asked == .switchOff)
        on.setHeld(true)
        on.moveBegan(seq: 2, length: 0.22)
        #expect(starts == 1)  // held: the link does not start
        #expect(on.moveEnded(seq: 2)?.asked == .held)
    }
}

/// Move-120 (log only): each move's line says how many link ticks drew a new place, and since
/// plan 3b (CTO 12-19) its frames and fps count those drawn steps.
@Suite struct MoveDrawnStepsTests {
    @Test func noMoveAsksWhenNoneRuns() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noMoveAsksWhenNoneRuns") }

        var r = FrameRateRequest(enabled: true)
        #expect(!r.moveAsks(at: 0))
        r.moveBegan(seq: 1, length: 0.3, at: 0)
        #expect(r.moveAsks(at: 0.1))
        #expect(!r.moveAsks(at: 0.7))  // past its cap
        r.moveBegan(seq: 2, length: 0.3, at: 1)
        r.setHeld(true)
        #expect(!r.moveAsks(at: 1.1))  // away or dark
        var off = FrameRateRequest(enabled: false)
        off.moveBegan(seq: 1, length: 0.3, at: 0)
        #expect(!off.moveAsks(at: 0.1))
    }

    @Test func theDrawnStepsCountForTheRunningMove() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theDrawnStepsCountForTheRunningMove") }

        var r = FrameRateRequest(enabled: true)
        r.drawnStep(at: 0)  // no move: nothing
        r.moveBegan(seq: 1, length: 0.3, at: 0)
        r.drawnStep(at: 0.01)
        r.drawnStep(at: 0.02)
        let report = r.moveEnded(seq: 1)
        #expect(report?.drawn == 2)
        #expect(report?.drawnTimes == [0.01, 0.02])
        #expect(report?.clocked == false)
        r.moveBegan(seq: 2, length: 0.3, at: 1, clocked: true)
        r.setHeld(true)
        r.drawnStep(at: 1.01)  // away or dark: not counted
        let held = r.moveEnded(seq: 2)
        #expect(held?.drawn == 0)
        #expect(held?.clocked == true)
    }

    /// Build 138 (switch on): "17 frames, 60 fps" from SwiftUI's frames while 33 steps were
    /// drawn. The line now counts the drawn steps.
    @Test func theMoveLineCountsTheDrawnSteps() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMoveLineCountsTheDrawnSteps") }

        let swiftUI = (0..<17).map { 10 + Double($0) / 60 }
        let drawn = (0..<33).map { 10 + Double($0) / 120 }
        let report = FrameRateRequest.MoveReport(asked: .yes, period: 1.0 / 120, ticks: 35, drawn: 33,
                                                 drawnTimes: drawn, clocked: true)
        let line = MoveFrames.line("push", times: swiftUI, screenMax: 120, lowPower: false, request: report)
        #expect(line == "move push: 267 ms, 33 frames, 120 fps, longest gap 8 ms, screen max 120, low power no, "
            + "asked 120 yes, display 8.3 ms, link ticks 35, drawn steps 33, clocked yes")
        // Not measured (a flip) or fewer than 2 steps: SwiftUI's frames, as before.
        let flip = FrameRateRequest.MoveReport(asked: .yes, period: 1.0 / 120, ticks: 35)
        #expect(MoveFrames.line("flip", times: swiftUI, screenMax: 120, lowPower: false, request: flip)
            .hasPrefix("move flip: 267 ms, 17 frames, 60 fps"))
        let one = FrameRateRequest.MoveReport(asked: .yes, period: 1.0 / 120, ticks: 35, drawn: 1, drawnTimes: [10])
        #expect(MoveFrames.line("pop", times: swiftUI, screenMax: 120, lowPower: false, request: one)
            .hasPrefix("move pop: 267 ms, 17 frames, 60 fps"))
    }

    @Test func theMoveLineSaysTheDeviceState() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theMoveLineSaysTheDeviceState") }

        let times = (0..<17).map { 10 + Double($0) / 60 }
        let device = MoveFrames.Device(thermal: "fair", reduceMotion: false)
        let line = MoveFrames.line("push", times: times, screenMax: 120, lowPower: false, device: device,
                                   request: .init(asked: .yes, period: 1.0 / 120, ticks: 35, drawn: 16))
        #expect(line.contains("screen max 120, low power no, thermal fair, reduce motion no, asked 120 yes"))
        let plain = MoveFrames.line("push", times: times, screenMax: 120, lowPower: false)
        #expect(!plain.contains("thermal"))
    }

    @Test func aPhaseHeldOnlyInPartSaysSo() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPhaseHeldOnlyInPartSaysSo") }

        var r = FrameRateRequest(enabled: true)
        r.fast(until: 20, at: 0)
        r.setHeld(true, at: 1)
        r.setHeld(false, at: 2)
        #expect(r.phase(from: 0.5, to: 5).asked == .heldPart)
        #expect(FrameRateRequest.Asked.heldPart.text == "asked 120 yes, app away or dark for part")
        #expect(r.phase(from: 1.2, to: 1.8).asked == .held)
        #expect(r.phase(from: 3, to: 5).asked == .yes)
    }
}
