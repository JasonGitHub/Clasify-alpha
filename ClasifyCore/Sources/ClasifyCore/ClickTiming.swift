import Foundation
import Synchronization

/// #1492: when a wheel step's click starts on the iPhone. A click that starts as soon as it can waits
/// for the next sound buffer (23 ms on the speaker), so an even turn sounded uneven. Now each click
/// starts one fixed delay after its own step, at an exact sample. Times are seconds on one clock.
public enum ClickTiming {
    /// The delay with a buffer of about 10 ms, which the app asks iOS for (`bufferHint`).
    public static let delay = 0.030
    public static let bufferHint = 0.010

    /// The one delay of every click while the engine runs: iOS can prepare about two buffers ahead,
    /// and 5 ms more are for the step to reach the engine. 30 ms up to a buffer of 12.5 ms.
    public static func delay(buffer: Double) -> Double { max(delay, 2 * buffer + 0.005) }
}

/// #1492 (log only): a number that the sound thread counts up and any thread reads.
public final class ClickCount: Sendable {
    private let value = Atomic<Int>(0)
    public init() {}
    func add() { value.wrappingAdd(1, ordering: .relaxed) }
    /// The count since the last `take`.
    public func take() -> Int { value.exchange(0, ordering: .relaxed) }
}

/// #1492: puts each click into the sound buffers at its exact sample. One thread adds clicks (`add`);
/// the sound output's real-time thread asks for one buffer after the other (`render`).
///
/// A click goes from one to the other through a fixed ring of atomic start times: no lock. `render`
/// takes no memory and waits for nothing. It uses only memory made in `init`.
///
/// @unchecked Sendable is safe: `sound` never changes after `init`, `ring` is atomic, and only
/// `render` uses `playing`, which one output calls one buffer at a time.
public final class ClickMixer: @unchecked Sendable {
    /// A click taken from the ring. `next`: its next sample; -1: it waits for its start.
    private struct Click { var start = 0.0, next = -1, on = false }
    /// Room for 60 ms of clicks at over 200 a second.
    static let room = 16

    private let sound: UnsafeMutableBufferPointer<Float>
    /// Start times in seconds, as bits; 0 is an empty place.
    private let ring: UnsafeMutablePointer<Atomic<UInt64>>
    private let playing: UnsafeMutablePointer<Click>
    private let rate: Double
    private let late: ClickCount
    private let asked = Atomic<Bool>(false)

    /// `sound`: the click's samples at `rate`. `late` counts the clicks that start after their time.
    public init(sound: [Float], rate: Double, late: ClickCount) {
        self.sound = .allocate(capacity: sound.count)
        _ = self.sound.initialize(from: sound)
        ring = .allocate(capacity: Self.room)
        playing = .allocate(capacity: Self.room)
        for i in 0..<Self.room {
            (ring + i).initialize(to: Atomic(0))
            (playing + i).initialize(to: Click())
        }
        self.rate = rate
        self.late = late
    }

    deinit {
        ring.deinitialize(count: Self.room)
        ring.deallocate()
        playing.deallocate()
        sound.deallocate()
    }

    /// Whether the output has asked for a buffer.
    public var running: Bool { asked.load(ordering: .acquiring) }

    /// A click that starts at `start`, in seconds over 0. False: no room, it is not taken.
    public func add(at start: Double) -> Bool {
        for i in 0..<Self.room where ring[i].load(ordering: .acquiring) == 0 {
            ring[i].store(start.bitPattern, ordering: .releasing)
            return true
        }
        return false
    }

    /// Fills the buffer that starts at `time`. A click whose time is over starts with the buffer and
    /// counts as late: it is never lost. False: the buffer is silent.
    public func render(_ out: UnsafeMutableBufferPointer<Float>, at time: Double) -> Bool {
        asked.store(true, ordering: .releasing)
        out.update(repeating: 0)
        var any = false
        for i in 0..<Self.room {
            if !playing[i].on { take(i) }
            guard playing[i].on else { continue }
            var to = 0
            if playing[i].next < 0 {
                let frame = ((playing[i].start - time) * rate).rounded()
                guard frame < Double(out.count) else { continue }  // a later buffer
                if frame < -0.001 * rate { late.add() }  // less than 1 ms is the clock's own error
                to = max(0, Int(frame))
                playing[i].next = 0
            }
            let from = playing[i].next, count = min(out.count - to, sound.count - from)
            for k in 0..<count { out[to + k] += sound[from + k] }
            playing[i].next = from + count
            if from + count >= sound.count { playing[i].on = false }
            any = true
        }
        return any
    }

    /// One click from the ring to the free place `i`.
    private func take(_ i: Int) {
        for k in 0..<Self.room where ring[k].load(ordering: .relaxed) != 0 {
            let bits = ring[k].exchange(0, ordering: .acquiringAndReleasing)
            playing[i] = Click(start: Double(bitPattern: bits), on: true)
            return
        }
    }
}

/// #1492 (log only): the clicks of one wheel touch, for one play log line. No names, no IDs.
public struct ClickTouch: Equatable, Sendable {
    public var clicks = 0, late = 0
    /// Clicks made the old way, at once: the engine did not run yet.
    public var old = 0
    public var delay: Double?, buffer: Double?

    public init() {}

    /// "wheel clicks: 14, 0 late, 1 at once, delay 30.0 ms, buffer 10.0 ms"; nil with no click.
    public var line: String? {
        guard clicks > 0 else { return nil }
        func ms(_ x: Double?) -> String { x.map { String(format: "%.1f ms", $0 * 1000) } ?? "-" }
        return "wheel clicks: \(clicks), \(late) late, \(old) at once, delay \(ms(delay)), buffer \(ms(buffer))"
    }
}
