import Testing

@testable import ClasifyCore

/// #1492: even steps give even click starts.
@Suite struct ClickTimingTests {
    static let rate = 44_100.0

    @Test func twentyEvenStepsGiveEvenStarts() {
        let buffer = 0.010, delay = ClickTiming.delay(buffer: buffer)
        let starts = (0..<20).map { i -> Int64 in
            let step = 7.001 + Double(i) * 0.050
            // The engine's last buffer, another one for each step: the grid must not show.
            let block = Int64((step * Self.rate / 441).rounded(.down)) * 441
            let start = ClickTiming.sample(at: step + delay, knownTime: Double(block) / Self.rate, knownSample: block, rate: Self.rate)
            #expect(!ClickTiming.late(sample: start, lastRender: block, buffer: buffer, rate: Self.rate))
            return start
        }
        #expect(zip(starts, starts.dropFirst()).allSatisfy { $1 - $0 == 2205 }, "\(starts)")
        #expect(starts[0] == Int64((7.031 * Self.rate).rounded()))
    }

    /// 30 ms with the buffer the app asks for, also when iOS rounds it up a little (512 at 48 kHz);
    /// one longer delay when iOS keeps its long buffer.
    @Test func theDelayFitsTheBuffer() {
        #expect(ClickTiming.delay(buffer: 0.005) == 0.030)
        #expect(ClickTiming.delay(buffer: 0.010) == 0.030)
        #expect(ClickTiming.delay(buffer: 512 / 48_000) == 0.030)
        #expect(abs(ClickTiming.delay(buffer: 1024 / 44_100) - 0.0514) < 0.0001)
    }

    @Test func aStartInTheRenderedBufferIsLate() {
        #expect(ClickTiming.late(sample: 1440, lastRender: 1000, buffer: 0.010, rate: Self.rate))
        #expect(!ClickTiming.late(sample: 1441, lastRender: 1000, buffer: 0.010, rate: Self.rate))
    }

    @Test func theLineHasNumbersOnly() {
        var touch = ClickTouch()
        #expect(touch.line == nil)
        (touch.clicks, touch.late, touch.old) = (14, 2, 1)
        #expect(touch.line == "wheel clicks: 14, 2 late, 1 at once, delay -, buffer -")
        (touch.delay, touch.buffer) = (0.030, 0.010)
        #expect(touch.line == "wheel clicks: 14, 2 late, 1 at once, delay 30.0 ms, buffer 10.0 ms")
    }
}
