import AVFoundation
import ClasifyCore
import Foundation
import Synchronization

/// What `EvenClicker` plays through. It calls these only on its own serial queue.
protocol ClickOutput: Sendable {
    /// Starts the sound output. The real buffer length in seconds, or nil when it does not run.
    func start() -> Double?
    /// One click that starts at `start` (seconds, the clock of `EvenClicker.now`).
    func play(at start: Double) -> ClickResult
    /// The clicks that started late since the last ask (from any thread).
    func takeLate() -> Int
    func stop()
}

/// `full`: too many clicks wait, so this one is not taken. The output runs on.
enum ClickResult { case taken, full, notRunning }

/// #1492, the iPhone only (the Mac keeps `Clicker`): the clicks of the wheel's steps, each one
/// fixed delay after its own step (`ClickTiming`). The engine starts at a touch on the wheel, off
/// the main actor, and stops `idle` seconds after the last use. While it does not run, a step
/// makes today's click (`Clicker`) at once, so no step is silent. Presses stay with `Clicker`.
public final class EvenClicker: Sendable {
    public static let shared = EvenClicker(output: ClickEngine(), old: { Clicker.shared.click() })

    static let idle = 3.0
    /// After a start that failed (a call), the next try waits this long.
    static let retry = 1.0

    private struct State {
        /// The delay of every click while the engine runs; nil while it does not.
        var delay: Double?
        var starting = false
        var used = 0.0, failed = -Double.infinity
        var run = 0  // which start the idle check belongs to
        var touch = ClickTouch()
    }
    private let state = Mutex(State())
    private let queue = DispatchQueue(label: "EvenClicker", qos: .userInteractive)
    private let output: any ClickOutput
    private let old: @Sendable () -> Void
    private let now: @Sendable () -> Double
    private let log: @Sendable (String) -> Void

    init(output: any ClickOutput, old: @escaping @Sendable () -> Void,
         now: @escaping @Sendable () -> Double = { AVAudioTime.seconds(forHostTime: mach_absolute_time()) },
         log: @escaping @Sendable (String) -> Void = { PlayLog.shared.add($0) }) {
        self.output = output
        self.old = old
        self.now = now
        self.log = log
    }

    /// A finger touches the wheel: the engine starts, so it runs at the first step.
    public func touchDown(clicker: Bool) {
        writeLine()  // the last touch's clicks, before this touch's first step
        if clicker { wake() }
    }

    /// One step's click. Returns how long the step's tap waits to come with it: 0 with the Clicker
    /// off, which makes no sound, and for today's click.
    /// CLA-414: `age` is how long ago the finger made the step (`InputAge`); the delay counts from there.
    public func step(clicker: Bool, age: Double = 0) -> Double {
        guard clicker else { return 0 }
        let at = now()
        let delay = state.withLock { s in
            s.used = at
            s.touch.clicks += 1
            if s.delay == nil { s.touch.old += 1 }
            return s.delay
        }
        guard let delay else {
            old()
            wake()
            return 0
        }
        queue.async { self.play(at: at - age + delay) }
        return max(delay - age, 0)
    }

    private func play(at start: Double) {
        let result = output.play(at: start)
        guard result != .taken else { return }
        state.withLock { s in
            s.touch.old += 1
            if result == .notRunning { s.delay = nil }
        }
        old()
        // A call or a new route stopped it. A full output keeps its waiting clicks: no restart.
        if result == .notRunning { wake() }
    }

    private func wake() {
        let at = now()
        let go = state.withLock { s in
            s.used = at
            guard s.delay == nil, !s.starting, at - s.failed >= Self.retry else { return false }
            s.starting = true
            return true
        }
        guard go else { return }
        queue.async {
            let buffer = self.output.start()
            let run = self.state.withLock { s in
                s.starting = false
                s.delay = buffer.map { ClickTiming.delay(buffer: $0) }
                (s.touch.delay, s.touch.buffer) = (s.delay, buffer)
                if buffer == nil { s.failed = at }
                s.run += 1
                return s.run
            }
            if buffer != nil { self.stopLater(run, after: Self.idle) }
        }
    }

    private func stopLater(_ run: Int, after seconds: Double) {
        queue.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self else { return }
            let left: Double? = self.state.withLock { s in
                guard s.run == run, s.delay != nil else { return nil }
                let left = Self.idle - (self.now() - s.used)
                if left <= 0 { s.delay = nil }
                return left
            }
            guard let left else { return }
            if left > 0 { return self.stopLater(run, after: left) }
            self.output.stop()
            self.writeLine()
        }
    }

    /// The line of the clicks since the last one, at the next touch or when the engine stops.
    private func writeLine() {
        let late = output.takeLate()
        let line = state.withLock { s in
            s.touch.late = late
            let line = s.touch.line
            (s.touch.clicks, s.touch.late, s.touch.old) = (0, 0, 0)
            return line
        }
        if let line { log(line) }
    }
}

/// The clicks through one `AVAudioEngine`: `ClickMixer` puts each into the output's own buffers. (An
/// `AVAudioPlayerNode` lost clicks without an error: job 162475985799, 3 of 20.) It changes nothing of
/// the audio session. AVAudioEngine is not Sendable. This is safe because `EvenClicker` calls this
/// class only on its one serial queue (the offline test: only on its own thread). `takeLate` reads
/// only an atomic, and the output's thread has only the mixer.
final class ClickEngine: ClickOutput, @unchecked Sendable {
    /// Both are made at each start, so they take the rate of the output now. A test gives its engine.
    private var engine: AVAudioEngine?
    private var mixer: ClickMixer?
    private let testEngine: AVAudioEngine?
    private let late = ClickCount()

    init(engine: AVAudioEngine? = nil) { testEngine = engine }

    func start() -> Double? {
        stop()  // after a call or a new route, from the start
        let engine = testEngine ?? AVAudioEngine()
        // The output's rate, so nothing between here and there changes a click's time.
        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        guard rate > 0, let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) else { return nil }
        let mixer = ClickMixer(sound: Clicker.samples(rate: rate).map { Float($0) / 32768 }, rate: rate, late: late)
        let source = Self.source(mixer, format: format, offline: engine.isInManualRenderingMode)
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        guard (try? engine.start()) != nil else { return nil }
        (self.engine, self.mixer) = (engine, mixer)
        if engine.isInManualRenderingMode { return Double(engine.manualRenderingMaximumFrameCount) / rate }
        // Ready when the output asked for its first buffer. Until then a step makes today's click.
        for _ in 0..<100 where !mixer.running { Thread.sleep(forTimeInterval: 0.005) }
        guard mixer.running else { stop(); return nil }
        #if os(iOS)
        return AVAudioSession.sharedInstance().ioBufferDuration
        #else
        return ClickTiming.bufferHint  // the Mac makes no clicks here
        #endif
    }

    /// The click in both channels at its own level. The block runs on the real-time thread: it takes
    /// no lock and no memory (`ClickMixer`).
    private static func source(_ mixer: ClickMixer, format: AVAudioFormat, offline: Bool) -> AVAudioSourceNode {
        // The length of one tick of a time stamp: of the machine's clock, or of a sample in a test.
        let tick = offline ? 1 / format.sampleRate : AVAudioTime.seconds(forHostTime: 1_000_000_000) / 1_000_000_000
        return AVAudioSourceNode(format: format) { silence, stamp, _, output in
            let channels = UnsafeMutableAudioBufferListPointer(output)
            var any = false
            // An output that gives no time stays silent, and `start` fails: every step is today's click.
            let timed = offline || stamp.pointee.mFlags.contains(.hostTimeValid)
            let time = tick * (offline ? stamp.pointee.mSampleTime : Double(stamp.pointee.mHostTime))
            for i in 0..<channels.count {
                let out = UnsafeMutableBufferPointer<Float>(channels[i])
                if !timed {
                    out.update(repeating: 0)
                } else if i == 0 {
                    any = mixer.render(out, at: time)
                } else {
                    let first = UnsafeMutableBufferPointer<Float>(channels[0])
                    for k in 0..<min(out.count, first.count) { out[k] = first[k] }
                }
            }
            silence.pointee = ObjCBool(!any)
            return noErr
        }
    }

    func play(at start: Double) -> ClickResult {
        guard let engine, engine.isRunning, let mixer else { return .notRunning }
        return mixer.add(at: start) ? .taken : .full
    }

    func takeLate() -> Int { late.take() }

    func stop() {
        engine?.stop()
        (engine, mixer) = (nil, nil)
    }
}
