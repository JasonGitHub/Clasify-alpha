import AVFoundation
import ClasifyCore
import Foundation
import Synchronization
import Testing

@testable import ClasifySkins

/// #1492: the iPhone's wheel clicks. The engine that the phone uses renders here to memory, with no
/// sound output, so the samples show where each click starts.
@Suite struct EvenClickerTests {
    /// 20 steps, 50 ms apart, through buffers of 1,024 samples (the phone speaker's old grid):
    /// each click starts 2,205 samples after the last one, with the samples of today's click.
    @Test func twentyEvenStepsStartOnEvenSamples() throws {
        let rate = Double(Clicker.sampleRate), block: AVAudioFrameCount = 1024
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2))
        let audio = AVAudioEngine()
        try audio.enableManualRenderingMode(.offline, format: format, maximumFrameCount: block)
        let clicks = ClickEngine(engine: audio)
        let buffer = try #require(clicks.start())
        let delay = ClickTiming.delay(buffer: buffer)
        let part = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: block))
        var left: [Float] = [], right: [Float] = []
        var steps = (0..<20).map { 0.101 + Double($0) * 0.050 }
        while left.count < Int(1.3 * rate) {
            // The steps that came while the last buffer was rendered.
            while let step = steps.first, step < Double(left.count) / rate {
                #expect(clicks.play(at: step + delay) == .taken, "step at \(step) s")
                steps.removeFirst()
            }
            #expect(try audio.renderOffline(block, to: part) == .success)
            let data = try #require(part.floatChannelData)
            left += UnsafeBufferPointer(start: data[0], count: Int(part.frameLength))
            right += UnsafeBufferPointer(start: data[1], count: Int(part.frameLength))
        }
        clicks.stop()
        #expect(clicks.takeLate() == 0)
        let click = Clicker.samples.map { Float($0) / 32768 }
        let loud = try #require(click.firstIndex { abs($0) > 0.02 })
        var starts: [Int] = [], i = 0
        while i < left.count {
            if abs(left[i]) > 0.02 { starts.append(i - loud); i += click.count } else { i += 1 }
        }
        let gaps = zip(starts, starts.dropFirst()).map { $1 - $0 }
        print("even clicks: starts \(starts), gaps \(gaps), on the 1024 grid \(starts.map { $0 % 1024 })")
        #expect(starts.count == 20 && gaps.allSatisfy { $0 == 2205 })
        #expect(starts.first == Int(((0.101 + delay) * rate).rounded()))
        for start in starts where start >= 0 && start + click.count <= left.count {
            let off = click.indices.map { max(abs(left[start + $0] - click[$0]), abs(right[start + $0] - click[$0])) }.max() ?? 1
            #expect(off < 0.001, "the click at \(start) is another sound: \(off)")
        }
    }

    /// The first click after the engine's start, asked for before the first buffer, sounds whole.
    @Test func theFirstClickAfterTheStartSounds() throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2))
        let audio = AVAudioEngine()
        try audio.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 441)
        let clicks = ClickEngine(engine: audio)
        #expect(clicks.play(at: 0.030) == .notRunning)  // not started: the phone makes today's click
        #expect(try #require(clicks.start()) == 0.010)
        #expect(clicks.play(at: 0.030) == .taken)
        let part = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 441))
        var left: [Float] = []
        for _ in 0..<6 {
            #expect(try audio.renderOffline(441, to: part) == .success)
            left += UnsafeBufferPointer(start: try #require(part.floatChannelData)[0], count: Int(part.frameLength))
        }
        clicks.stop()
        #expect(clicks.play(at: 1) == .notRunning)
        let click = Clicker.samples.map { Float($0) / 32768 }
        let off = click.indices.map { abs(left[1323 + $0] - click[$0]) }.max() ?? 1
        #expect(off < 0.001 && clicks.takeLate() == 0, "the first click is another sound: \(off)")
    }

    /// The Mac's click stays bit for bit: the samples are those of the bundled WAV. At 48 kHz it is
    /// the same click: as long, and as loud.
    @Test func theClickAt48kHzIsTheSameAndTheMacsDoesNotChange() throws {
        let wav = try Data(contentsOf: #require(Clicker.classicURL))
        let pcm = Clicker.samples(rate: 44_100)
        #expect(pcm == Clicker.samples && pcm.count == 528)
        #expect(pcm.flatMap { [UInt8(truncatingIfNeeded: $0), UInt8(truncatingIfNeeded: $0 >> 8)] } == Array(wav.dropFirst(44)))
        let high = Clicker.samples(rate: 48_000)
        #expect(high.count == 575)
        func energy(_ samples: [Int16], _ rate: Double) -> Double { samples.reduce(0) { $0 + Double($1) * Double($1) } / rate }
        #expect(abs(energy(high, 48_000) / energy(pcm, 44_100) - 1) < 0.01)
    }

    /// An output that the test holds in its start.
    final class FakeOutput: ClickOutput {
        struct Calls { var starts = 0, stops = 0, played: [Double] = [], runs = true, full = false, buffer: Double? = 0.010 }
        let calls = Mutex(Calls())
        let gate = DispatchSemaphore(value: 0)
        func start() -> Double? {
            gate.wait()
            return calls.withLock { $0.starts += 1; $0.runs = $0.buffer != nil; return $0.buffer }
        }
        func play(at start: Double) -> ClickResult {
            calls.withLock { c in
                guard c.runs else { return .notRunning }
                if !c.full { c.played.append(start) }
                return c.full ? .full : .taken
            }
        }
        func takeLate() -> Int { 0 }
        func stop() { calls.withLock { $0.stops += 1 } }
    }

    final class Phone: Sendable {
        let output = FakeOutput()
        let old = Mutex(0), time = Mutex(100.0), lines = Mutex<[String]>([])
        func clicker() -> EvenClicker {
            EvenClicker(output: output, old: { self.old.withLock { $0 += 1 } }, now: { self.time.withLock { $0 } },
                        log: { line in self.lines.withLock { $0.append(line) } })
        }
        var oldClicks: Int { old.withLock { $0 } }
        var played: [Double] { output.calls.withLock { $0.played } }
        var starts: Int { output.calls.withLock { $0.starts } }
    }

    /// Waits until `done`, 5 s at most.
    static func until(_ done: () -> Bool) async throws {
        for _ in 0..<1000 {
            if done() { return }  // asked once more it could step again
            try await Task.sleep(for: .milliseconds(5))
        }
        Issue.record("not done in 5 s")
    }

    /// The first step after touch-down comes while the engine still starts: today's click, at once,
    /// with its tap. Then every step has the one delay.
    @Test func theFirstStepClicksWhileTheEngineStarts() async throws {
        let phone = Phone(), clicker = phone.clicker()
        clicker.touchDown(clicker: true)
        #expect(clicker.step(clicker: true) == 0)
        #expect(phone.oldClicks == 1 && phone.played.isEmpty)
        phone.output.gate.signal()
        // `delay` is set just after the start; a step with no delay is today's click too.
        try await Self.until { clicker.step(clicker: true) > 0 }
        let before = phone.oldClicks
        phone.time.withLock { $0 = 101 }
        #expect(clicker.step(clicker: true) == 0.030)
        try await Self.until { phone.played.last == 101 + 0.030 }
        #expect(phone.oldClicks == before && phone.starts == 1)
        clicker.touchDown(clicker: true)
        try await Self.until { !phone.lines.withLock { $0.isEmpty } }
        #expect(phone.lines.withLock { $0[0] }.hasSuffix("\(before) at once, delay 30.0 ms, buffer 10.0 ms"))
    }

    /// CLA-414: a step that reached the store late clicks at its own time; its tap waits as much less.
    @Test func aStepThatWaitedClicksAtItsOwnTime() async throws {
        let phone = Phone(), clicker = phone.clicker()
        clicker.touchDown(clicker: true)
        phone.output.gate.signal()
        try await Self.until { clicker.step(clicker: true) > 0 }
        phone.time.withLock { $0 = 101 }
        #expect(abs(clicker.step(clicker: true, age: 0.012) - 0.018) < 1e-9)
        try await Self.until { abs((phone.played.last ?? 0) - 101.018) < 1e-6 }
        #expect(clicker.step(clicker: true, age: 0.050) == 0)  // its time is over: at once
    }

    /// A call stops the engine: the step still clicks, today's way, and the engine starts again.
    @Test func aStoppedEngineLosesNoClick() async throws {
        let phone = Phone(), clicker = phone.clicker()
        clicker.touchDown(clicker: true)
        phone.output.gate.signal()
        try await Self.until { clicker.step(clicker: true) > 0 }
        try await Self.until { !phone.played.isEmpty }
        let before = phone.oldClicks
        phone.output.calls.withLock { $0.runs = false }
        #expect(clicker.step(clicker: true) > 0)
        try await Self.until { phone.oldClicks == before + 1 }
        phone.output.gate.signal()
        try await Self.until { phone.starts == 2 }
    }

    /// Too many clicks wait: this step makes today's click. The engine runs on, so the waiting clicks
    /// stay, and the next step goes through it.
    @Test func aFullEngineIsNotStartedAgain() async throws {
        let phone = Phone(), clicker = phone.clicker()
        clicker.touchDown(clicker: true)
        phone.output.gate.signal()
        try await Self.until { clicker.step(clicker: true) > 0 }
        try await Self.until { !phone.played.isEmpty }
        let before = phone.oldClicks, played = phone.played.count
        phone.output.calls.withLock { $0.full = true }
        #expect(clicker.step(clicker: true) == 0.030)
        try await Self.until { phone.oldClicks == before + 1 }
        phone.output.calls.withLock { $0.full = false }
        #expect(clicker.step(clicker: true) == 0.030)
        try await Self.until { phone.played.count == played + 1 }
        #expect(phone.oldClicks == before + 1 && phone.starts == 1)
    }

    /// An engine that cannot start: every step makes today's click.
    @Test func withoutTheEngineEachStepIsTodaysClick() async throws {
        let phone = Phone(), clicker = phone.clicker()
        phone.output.calls.withLock { $0.buffer = nil }
        clicker.touchDown(clicker: true)
        phone.output.gate.signal()
        try await Self.until { phone.starts == 1 }
        for _ in 0..<5 { #expect(clicker.step(clicker: true) == 0) }
        #expect(phone.oldClicks == 5 && phone.played.isEmpty && phone.starts == 1)
    }

    /// Clicker off: no click, no engine, and the tap comes at once.
    @Test func withTheClickerOffNothingSounds() async throws {
        let phone = Phone(), clicker = phone.clicker()
        phone.output.gate.signal()
        clicker.touchDown(clicker: false)
        for _ in 0..<5 { #expect(clicker.step(clicker: false) == 0) }
        try await Task.sleep(for: .milliseconds(50))
        #expect(phone.oldClicks == 0 && phone.played.isEmpty && phone.starts == 0 && phone.lines.withLock { $0.isEmpty })
    }
}
