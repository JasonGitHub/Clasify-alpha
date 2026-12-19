import Testing
@testable import ClasifyCore

/// Log only (CTO 12-19): Jason's log 4 had pushes at 60 fps with the Click lab switch "Screen
/// moves off the clock" left on, and nothing in the log said so.
@Suite struct ClickLabLogTests {
    @Test func theSwitchesLineSaysBothSwitches() {
        #expect(MoveFrames.switchesLine(clock60: false, movesOff: true)
            == "click lab switches: strip on clock at 60 Hz off, screen moves off the clock on")
        #expect(MoveFrames.switchesLine(clock60: true, movesOff: false)
            == "click lab switches: strip on clock at 60 Hz on, screen moves off the clock off")
    }

    @Test func theMoveLineEndsWithTheMovesSwitch() {
        let times = (0..<17).map { 10 + Double($0) / 60 }
        let on = MoveFrames.line("push", times: times, screenMax: 120, lowPower: false,
                                 request: .init(asked: .yes, period: 1.0 / 120), movesOff: true)
        #expect(on == "move push: 267 ms, 17 frames, 60 fps, longest gap 17 ms, screen max 120, low power no, "
            + "asked 120 yes, display 8.3 ms, moves off the clock on")
        let off = MoveFrames.line("pop", times: times, screenMax: 120, lowPower: false, movesOff: false)
        #expect(off.hasSuffix("low power no, moves off the clock off"))
        // With slow steps, the field stays before them.
        let noted = MoveFrames.line("push", times: times, screenMax: 120, lowPower: false,
                                    note: { _, _ in "(x)" }, movesOff: false)
        #expect(noted.contains("low power no, moves off the clock off; slow steps "))
        // Not given (flips, flights, the tests before): as before.
        #expect(!MoveFrames.line("flip", times: times, screenMax: 120, lowPower: false).contains("moves off"))
    }
}
