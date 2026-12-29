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
    func stop()
}

enum ClickResult { case onTime, late, notRunning }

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
    public func step(clicker: Bool) -> Double {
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
        queue.async { self.play(at: at + delay) }
        return delay
    }

    private func play(at start: Double) {
        switch output.play(at: start) {
        case .onTime: break
        case .late: state.withLock { $0.touch.late += 1 }
        case .notRunning:  // a call or a new route stopped it
            state.withLock { $0.delay = nil; $0.touch.old += 1 }
            old()
            wake()
        }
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
        let line = state.withLock { s in
            let line = s.touch.line
            (s.touch.clicks, s.touch.late, s.touch.old) = (0, 0, 0)
            return line
        }
        if let line { log(line) }
    }
}

/// The clicks through one `AVAudioEngine`, with the samples of `Clicker`. It changes nothing of the
/// audio session. AVAudioEngine is not Sendable. This is safe because `EvenClicker` calls this
/// class only on its one serial queue (the offline test: only on its own thread).
final class ClickEngine: ClickOutput, @unchecked Sendable {
    /// Made at the first start: the sound output must not start with the app.
    private lazy var engine = AVAudioEngine()
    /// A few, so clicks that overlap play together, as today.
    private let nodes: [AVAudioPlayerNode]
    private var next = 0, attached = false
    private var buffer = 0.0
    private static let rate = Double(Clicker.sampleRate)

    init(engine: AVAudioEngine? = nil) {
        nodes = (0..<4).map { _ in AVAudioPlayerNode() }
        if let engine { self.engine = engine }
    }

    /// The click in both channels at its own level.
    private lazy var click: AVAudioPCMBuffer? = {
        let samples = Clicker.samples
        guard let format = AVAudioFormat(standardFormatWithSampleRate: Self.rate, channels: 2),
              let click = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channels = click.floatChannelData else { return nil }
        click.frameLength = click.frameCapacity
        for (i, sample) in samples.enumerated() {
            for channel in 0..<2 { channels[channel][i] = Float(sample) / 32768 }
        }
        return click
    }()

    func start() -> Double? {
        guard let click else { return nil }
        stop()  // after a call or a new route, from the start
        if !attached {
            for node in nodes {
                engine.attach(node)
                engine.connect(node, to: engine.mainMixerNode, format: click.format)
            }
            attached = true
        }
        guard engine.outputNode.outputFormat(forBus: 0).sampleRate > 0, (try? engine.start()) != nil else { return nil }
        for node in nodes {
            guard engine.isRunning else { return nil }  // `play` on a stopped engine is an exception
            node.play()
        }
        if engine.isInManualRenderingMode {
            buffer = Double(engine.manualRenderingMaximumFrameCount) / Self.rate
            return buffer
        }
        #if os(iOS)
        buffer = AVAudioSession.sharedInstance().ioBufferDuration
        #else
        buffer = ClickTiming.bufferHint  // the Mac makes no clicks here
        #endif
        // The nodes have a time only after the first buffer. Until then a step makes today's click.
        for _ in 0..<100 where known(nodes[0]) == nil { Thread.sleep(forTimeInterval: 0.005) }
        guard nodes.allSatisfy({ known($0) != nil }) else { stop(); return nil }
        return buffer
    }

    func play(at start: Double) -> ClickResult {
        let node = nodes[next]
        guard engine.isRunning, let click, let last = known(node) else { return .notRunning }
        next = (next + 1) % nodes.count
        let sample = ClickTiming.sample(at: start, knownTime: last.time, knownSample: last.sample, rate: Self.rate)
        let late = ClickTiming.late(sample: sample, lastRender: last.sample, buffer: buffer, rate: Self.rate)
        // A late click starts as soon as it can. With its past time it could lose its first samples.
        node.scheduleBuffer(click, at: late ? nil : AVAudioTime(sampleTime: sample, atRate: Self.rate), options: [],
                            completionHandler: nil)
        return late ? .late : .onTime
    }

    func stop() {
        guard attached else { return }
        nodes.forEach { $0.stop() }
        engine.stop()
    }

    /// The start of the buffer rendered last: its time, and its sample on the node's own count.
    private func known(_ node: AVAudioPlayerNode) -> (time: Double, sample: Int64)? {
        guard let render = node.lastRenderTime, render.isSampleTimeValid,
              let player = node.playerTime(forNodeTime: render), player.sampleRate == Self.rate else { return nil }
        if engine.isInManualRenderingMode { return (Double(player.sampleTime) / Self.rate, player.sampleTime) }
        guard render.isHostTimeValid else { return nil }
        return (AVAudioTime.seconds(forHostTime: render.hostTime), player.sampleTime)
    }
}
