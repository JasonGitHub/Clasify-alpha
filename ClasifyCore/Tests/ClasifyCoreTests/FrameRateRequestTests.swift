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
        var r = FrameRateRequest(enabled: true)
        r.moveBegan(seq: 3, length: 0.3, at: 0)
        for (i, p) in [1.0 / 60, 1.0 / 60, 1.0 / 60, 1.0 / 120, 1.0 / 60].enumerated() {
            _ = r.tick(at: Double(i) * 0.02, period: p, gliding: false)
        }
        let v7 = r.moveEnded(seq: 3)
        #expect(v7 == .init(asked: .yes, period: 1.0 / 60, ticks: 5, kind: .a, drawn: 0))
        r.moveBegan(seq: 4, length: 0.3, at: 1)
        let v8 = r.moveEnded(seq: 4)
        #expect(v8 == .init(asked: .yes, period: nil, ticks: 0, kind: .b, drawn: 0,
                             updateTicks: 0, updateEvery: nil))  // no tick yet
    }

    @Test func theCapLetsGoOfAMoveThatNeverEnds() {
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
        var r = FrameRateRequest(enabled: true)
        #expect(r.wanted(at: 5, gliding: true))
        let v15 = r.tick(at: 9, period: 1.0 / 120, gliding: true)
        #expect(v15)  // a coast past 1.5 s goes on
        let v16 = r.tick(at: 9.1, period: 1.0 / 120, gliding: false)
        #expect(!v16)
        #expect(r.glideAsked == .yes)
    }

    @Test func aMoveAndAGlideTogetherEndWhenBothEnd() {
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
        var r = FrameRateRequest(enabled: true)
        r.moveBegan(seq: 1, length: 0.3, at: 0)
        r.setHeld(true)
        #expect(!r.wanted(at: 0.1, gliding: false) && !r.wanted(at: 0.1, gliding: true))
        let v1 = r.tick(at: 0.1, period: 1.0 / 120, gliding: true)
        #expect(!v1)
        let v2 = r.moveEnded(seq: 1)
        #expect(v2 == .init(asked: .held, period: nil, ticks: 0, kind: .a, drawn: 0))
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
        var r = FrameRateRequest(enabled: false)
        r.moveBegan(seq: 1, length: 0.3, at: 0)
        #expect(!r.wanted(at: 0.1, gliding: false) && !r.wanted(at: 0.1, gliding: true))
        let v22 = r.tick(at: 0.1, period: 1.0 / 60, gliding: true)
        #expect(!v22)
        let v23 = r.moveEnded(seq: 1)
        #expect(v23 == .init(asked: .switchOff, period: nil, ticks: 0, kind: .a, drawn: 0))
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

    /// The glide line ends with what the glide asked; with no answer it is as before.
    @MainActor @Test func theGlideLineTellsWhatWasAsked() {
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
        var clock = 10.0
        var starts = 0
        let on = FrameRateRequests(enabled: true, now: { clock })
        on.onMoveStart = { starts += 1 }
        on.moveBegan(seq: 1, length: 0.22)
        #expect(starts == 1 && on.request.wanted(at: clock, gliding: false))
        clock = 10.1
        #expect(on.tick(at: clock, period: 1.0 / 120, gliding: false))
        #expect(on.moveEnded(seq: 1) == .init(asked: .yes, period: 1.0 / 120, ticks: 1, kind: .a, drawn: 0))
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

/// Move-120 (CTO plan review 12-18, log only): screen moves take turns between the two ways of
/// asking (A, B), and each move's line says which one it was and how many drawn steps it had.
@Suite struct MoveLinkKindTests {
    @Test func movesTakeTurnsAThenBThenC() {
        var r = FrameRateRequest(enabled: true)
        var kinds: [FrameRateRequest.LinkKind?] = []
        for seq in 1...4 {
            r.moveBegan(seq: seq, length: 0.3, at: Double(seq))
            kinds.append(r.moveKind(at: Double(seq) + 0.1))
            _ = r.moveEnded(seq: seq)
        }
        #expect(kinds == [.a, .b, .c, .a])
        // A move that a new one cut short still counts: the turns go on.
        r.moveBegan(seq: 5, length: 0.3, at: 10)
        r.moveBegan(seq: 6, length: 0.3, at: 10.1)
        #expect(r.moveKind(at: 10.2) == .c)
    }

    @Test func noKindWhenNoMoveAsks() {
        var r = FrameRateRequest(enabled: true)
        #expect(r.moveKind(at: 0) == nil)
        r.moveBegan(seq: 1, length: 0.3, at: 0)
        #expect(r.moveKind(at: 0.7) == nil)  // past its cap
        r.moveBegan(seq: 2, length: 0.3, at: 1)
        r.setHeld(true)
        #expect(r.moveKind(at: 1.1) == nil)  // away or dark: B is never asked either
        var off = FrameRateRequest(enabled: false)
        off.moveBegan(seq: 1, length: 0.3, at: 0)
        #expect(off.moveKind(at: 0.1) == nil)
    }

    @Test func theDrawnStepsCountForTheRunningMove() {
        var r = FrameRateRequest(enabled: true)
        r.drawnStep()  // no move: nothing
        r.moveBegan(seq: 1, length: 0.3, at: 0)
        r.drawnStep()
        r.drawnStep()
        let report = r.moveEnded(seq: 1)
        #expect(report?.drawn == 2)
        #expect(report?.kind == .a)
    }

    @Test func theMoveLineSaysTheKindAndTheDrawnSteps() {
        let times = (0..<17).map { 10 + Double($0) / 60 }
        let line = MoveFrames.line("push", times: times, screenMax: 120, lowPower: false,
                                   request: .init(asked: .yes, period: 1.0 / 120, ticks: 35, kind: .b, drawn: 34))
        #expect(line.hasSuffix("asked 120 yes, display 8.3 ms, link ticks 35, link kind B, drawn steps 34"))
    }

    // Move-120 probe (plan 2): S1 update link ticks, S2/S3 our clock steps, S3 device state.
    @Test func bCountsItsUpdateTicksAndTheirSpacing() {
        var r = FrameRateRequest(enabled: true)
        r.moveBegan(seq: 1, length: 0.3, at: 0)  // A
        r.updateTick(at: 0.01)  // an A move has no update link: not counted
        let a = r.moveEnded(seq: 1)
        #expect(a?.updateTicks == nil)
        #expect(a?.updateEvery == nil)
        r.moveBegan(seq: 2, length: 0.3, at: 1)  // B
        for i in 0..<4 { r.updateTick(at: 1 + Double(i) / 120) }
        let b = r.moveEnded(seq: 2)
        #expect(b?.updateTicks == 4)
        let every = b?.updateEvery ?? 0
        #expect(abs(every - 1.0 / 120) < 0.000_001)
    }

    @Test func ourClockStepsCountForTheRunningCMoveOnly() {
        var r = FrameRateRequest(enabled: true)
        r.ourStep()  // no move: nothing
        r.moveBegan(seq: 1, length: 0.3, at: 0)  // A
        r.ourStep()
        #expect(r.moveEnded(seq: 1)?.ourSteps == nil)
        r.moveBegan(seq: 2, length: 0.3, at: 1)  // B
        #expect(r.moveEnded(seq: 2)?.ourSteps == nil)
        r.moveBegan(seq: 3, length: 0.3, at: 2)  // C
        #expect(r.moveKind(at: 2.1) == .c)
        r.ourStep()
        r.ourStep()
        r.ourStep()
        let c = r.moveEnded(seq: 3)
        #expect(c?.ourSteps == 3)
        #expect(c?.updateTicks == nil)
        r.moveBegan(seq: 4, length: 0.3, at: 3)  // A
        r.moveBegan(seq: 5, length: 0.3, at: 4)  // B
        r.moveBegan(seq: 6, length: 0.3, at: 5)  // C
        r.setHeld(true)
        r.ourStep()  // away or dark: not counted
        #expect(r.moveEnded(seq: 6)?.ourSteps == 0)
    }

    // Move-120 plan 3 (CTO 12-19): a clocked move takes no turn and asks with the link alone.
    @Test func aClockedMoveIsAlwaysAAndTakesNoTurn() {
        var r = FrameRateRequest(enabled: true)
        r.moveBegan(seq: 1, length: 0.3, at: 0)  // A
        r.moveBegan(seq: 2, length: 0.3, at: 1, clocked: true)
        #expect(r.moveKind(at: 1.1) == .a)
        r.drawnStep()
        let clocked = r.moveEnded(seq: 2)
        #expect(clocked?.clocked == true)
        #expect(clocked?.kind == .a)
        #expect(clocked?.drawn == 1)
        #expect(clocked?.ourSteps == nil)
        #expect(clocked?.updateTicks == nil)
        r.moveBegan(seq: 3, length: 0.3, at: 2)  // the turns go on where they were: B
        #expect(r.moveKind(at: 2.1) == .b)
        #expect(r.moveEnded(seq: 3)?.clocked == false)
    }

    @Test func theMoveLineSaysClockedOnlyForAClockedMove() {
        let times = (0..<17).map { 10 + Double($0) / 60 }
        let clocked = FrameRateRequest.MoveReport(asked: .yes, period: 1.0 / 120, ticks: 35, kind: .a, drawn: 34,
                                                  clocked: true)
        let line = MoveFrames.line("push", times: times, screenMax: 120, lowPower: false, request: clocked)
        #expect(line.hasSuffix("link kind A, drawn steps 34, clocked yes"))
        let today = FrameRateRequest.MoveReport(asked: .yes, period: 1.0 / 120, ticks: 35, kind: .a, drawn: 16)
        let plain = MoveFrames.line("push", times: times, screenMax: 120, lowPower: false, request: today)
        #expect(plain.hasSuffix("link kind A, drawn steps 16"))  // the switch off: the line as before
    }

    @Test func theMoveLineSaysTheUpdateTicksAndOurClockSteps() {
        let times = (0..<17).map { 10 + Double($0) / 60 }
        let report = FrameRateRequest.MoveReport(asked: .yes, period: 1.0 / 120, ticks: 35, kind: .b, drawn: 16,
                                                 updateTicks: 33, updateEvery: 1.0 / 120, ourSteps: 34)
        let line = MoveFrames.line("push", times: times, screenMax: 120, lowPower: false, request: report)
        #expect(line.hasSuffix("link kind B, drawn steps 16, update ticks 33 every 8.3 ms, our clock steps 34"))
        #expect(FrameRateRequest.LinkKind.c.rawValue == "C")
        let one = FrameRateRequest.MoveReport(asked: .yes, period: 1.0 / 120, ticks: 2, kind: .b, drawn: 1,
                                              updateTicks: 1, updateEvery: nil, ourSteps: 1)
        let short = MoveFrames.line("pop", times: times, screenMax: 120, lowPower: false, request: one)
        #expect(short.hasSuffix("update ticks 1 every - ms, our clock steps 1"))
    }

    @Test func theMoveLineSaysTheDeviceState() {
        let times = (0..<17).map { 10 + Double($0) / 60 }
        let device = MoveFrames.Device(thermal: "fair", reduceMotion: false)
        let line = MoveFrames.line("push", times: times, screenMax: 120, lowPower: false, device: device,
                                   request: .init(asked: .yes, period: 1.0 / 120, ticks: 35, kind: .a, drawn: 16))
        #expect(line.contains("screen max 120, low power no, thermal fair, reduce motion no, asked 120 yes"))
        let plain = MoveFrames.line("push", times: times, screenMax: 120, lowPower: false)
        #expect(!plain.contains("thermal"))
    }

    @Test func aPhaseHeldOnlyInPartSaysSo() {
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
