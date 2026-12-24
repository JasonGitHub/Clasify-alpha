import Testing
@testable import ClasifyCore

/// CLA-304: the play log line of one screen move on the iPhone.
@Suite struct MoveFramesTests {
    @Test func eachMoveHasItsName() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) eachMoveHasItsName") }

        #expect(MoveFrames.name(.push, forward: true) == "push")
        #expect(MoveFrames.name(.push, forward: false) == "pop")
        #expect(MoveFrames.name(.doors, forward: true) == "doors open")
        #expect(MoveFrames.name(.doors, forward: false) == "doors close")
        #expect(MoveFrames.name(.flip, forward: true) == "flip")
        #expect(MoveFrames.name(.flip, forward: false) == "flip")
        #expect(MoveFrames.name(.fly, forward: true) == "fly")
        #expect(MoveFrames.name(.fly, forward: false) == "fly back")
    }

    @Test func aMoveAt120HzCountsItsFramesAndRate() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aMoveAt120HzCountsItsFramesAndRate") }

        // 27 frames, 1/120 s apart: 26 steps in 216.7 ms.
        let times = (0..<27).map { 10 + Double($0) / 120 }
        #expect(MoveFrames.line("push", times: times, screenMax: 120, lowPower: false)
            == "move push: 217 ms, 27 frames, 120 fps, longest gap 8 ms, screen max 120, low power no")
    }

    @Test func theLongestGapShowsADroppedFrame() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theLongestGapShowsADroppedFrame") }

        // 60 Hz steps with one 50 ms hold: 5 steps in 116.7 ms.
        let times = [0, 1.0 / 60, 2.0 / 60, 2.0 / 60 + 0.05, 3.0 / 60 + 0.05, 4.0 / 60 + 0.05]
        #expect(MoveFrames.line("fly back", times: times, screenMax: 120, lowPower: false)
            == "move fly back: 117 ms, 6 frames, 43 fps, longest gap 50 ms, screen max 120, low power no")
    }

    @Test func noFrameOrOneFrameHasNoRate() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noFrameOrOneFrameHasNoRate") }

        #expect(MoveFrames.line("flip", times: [], screenMax: 60, lowPower: false)
            == "move flip: 0 ms, 0 frames, - fps, longest gap - ms, screen max 60, low power no")
        #expect(MoveFrames.line("doors open", times: [3.5], screenMax: 120, lowPower: false)
            == "move doors open: 0 ms, 1 frame, - fps, longest gap - ms, screen max 120, low power no")
        #expect(MoveFrames.line("pop", times: [2, 2], screenMax: 120, lowPower: true)
            == "move pop: 0 ms, 2 frames, - fps, longest gap - ms, screen max 120, low power yes")
    }
}
