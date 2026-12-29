import Testing

@testable import ClasifyCore

/// #1492: even steps give even click starts.
@Suite struct ClickTimingTests {
    static let rate = 44_100.0

    /// A short sound with no zero in it, so each sample shows where it is.
    static let sound: [Float] = (1...528).map { Float($0) / 1000 }

    /// Renders `buffers` buffers of `size`; `before` gives the clicks that come before each one.
    static func render(_ mixer: ClickMixer, size: Int, buffers: Int, before: (Double) -> Void = { _ in }) -> [Float] {
        var all: [Float] = []
        for i in 0..<buffers {
            let time = 5 + Double(i * size) / rate
            before(time)
            var part = [Float](repeating: 9, count: size)
            part.withUnsafeMutableBufferPointer { _ = mixer.render($0, at: time) }
            all += part
        }
        return all
    }

    @Test(arguments: [441, 1024]) func twentyEvenStepsGiveEvenStarts(size: Int) {
        let delay = ClickTiming.delay(buffer: Double(size) / Self.rate), late = ClickCount()
        let mixer = ClickMixer(sound: Self.sound, rate: Self.rate, late: late)
        #expect(!mixer.running)
        var steps = (0..<20).map { 5.001 + Double($0) * 0.050 }
        let all = Self.render(mixer, size: size, buffers: Int(1.2 * Self.rate) / size) { time in
            while let step = steps.first, step < time {
                #expect(mixer.add(at: step + delay))
                steps.removeFirst()
            }
        }
        let first = Int(((0.001 + delay) * Self.rate).rounded())
        for k in 0..<20 { #expect(Array(all[(first + k * 2205)..<(first + k * 2205 + 528)]) == Self.sound, "click \(k)") }
        #expect(all.filter { $0 != 0 }.count == 20 * 528)
        #expect(late.take() == 0 && mixer.running)
    }

    /// A click that comes after its time starts with the next buffer, whole, and counts as late.
    @Test func aLateClickIsNotLost() {
        let late = ClickCount(), mixer = ClickMixer(sound: Self.sound, rate: Self.rate, late: late)
        _ = Self.render(mixer, size: 441, buffers: 2)
        #expect(mixer.add(at: 4.990))
        let all = Self.render(mixer, size: 441, buffers: 3)
        #expect(Array(all[..<528]) == Self.sound && all.filter { $0 != 0 }.count == 528)
        #expect(late.take() == 1)
        #expect(late.take() == 0)
    }

    /// Clicks at one time sound together. One that finds no room is refused, so the phone can make
    /// today's click for it.
    @Test func clicksOverlapAndAFullMixerSaysSo() {
        let mixer = ClickMixer(sound: Self.sound, rate: Self.rate, late: ClickCount())
        for _ in 0..<ClickMixer.room { #expect(mixer.add(at: 5)) }
        #expect(!mixer.add(at: 5))
        let all = Self.render(mixer, size: 1024, buffers: 1)
        #expect(abs(all[527] - Float(ClickMixer.room) * 0.528) < 0.001 && all[528] == 0)
        #expect(mixer.add(at: 6))
    }

    /// Clicks added on one thread while another one renders: each sounds once.
    @Test func noClickIsLostBetweenTwoThreads() async {
        let mixer = ClickMixer(sound: [1], rate: Self.rate, late: ClickCount()), clicks = 5_000
        let adding = Task.detached {
            for _ in 0..<clicks { while !mixer.add(at: 1) { await Task.yield() } }
        }
        let sum = await Task.detached {
            var part = [Float](repeating: 0, count: 64), sum = 0, quiet = 0
            while sum < clicks && quiet < 5_000_000 {
                part.withUnsafeMutableBufferPointer { _ = mixer.render($0, at: 5) }
                let heard = Int(part.reduce(0, +))
                sum += heard
                if heard == 0 { quiet += 1; await Task.yield() } else { quiet = 0 }
            }
            return sum
        }.value
        #expect(sum == clicks)
        await adding.value
    }

    /// 30 ms with the buffer the app asks for, also when iOS rounds it up a little (512 at 48 kHz);
    /// one longer delay when iOS keeps its long buffer.
    @Test func theDelayFitsTheBuffer() {
        #expect(ClickTiming.delay(buffer: 0.005) == 0.030)
        #expect(ClickTiming.delay(buffer: 0.010) == 0.030)
        #expect(ClickTiming.delay(buffer: 512 / 48_000) == 0.030)
        #expect(abs(ClickTiming.delay(buffer: 1024 / 44_100) - 0.0514) < 0.0001)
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
