import ClasifyCore
import QuartzCore
import SwiftUI

extension EnvironmentValues {
    /// CLA-304 (log only): the iPhone app gets each screen move's name and frame times here
    /// (`MoveFrames`). Nil on the Mac and in the tests: then no probe is drawn.
    /// CLA-364: with the move's 120 Hz request (`FrameRateRequests`), nil when there is none.
    @Entry public var moveFrames: (@MainActor @Sendable (_ name: String, _ times: [Double],
                                                         _ request: FrameRateRequest.MoveReport?) -> Void)? = nil
    /// CLA-364: the iPhone's 120 Hz request; the probe begins and ends each screen move in it. Nil on
    /// the Mac and in the tests.
    @Entry public var frameRateRequests: FrameRateRequests? = nil
    /// Move-120 (log only): a 1 x 1 marker the phone reads to see where the moving screen is
    /// drawn at each display tick. Nil on the Mac and in the tests: then nothing is added.
    @Entry public var moveMarker: (@MainActor @Sendable () -> AnyView)? = nil
    /// CLA-308 (log only): the iPhone's Cover Flow glide measure (`CoverFlowGlideProbe`). Nil on
    /// the Mac and in the tests: then the strip measures nothing.
    @Entry public var coverFlowGlide: CoverFlowGlideProbe? = nil
}

/// CLA-304: measures one screen move. CLA-364: it also holds the app's 120 Hz request from the
/// move's start to its end (`frameRateRequests`), with the move's `length` for the request's cap. On each `seq` (`AppState.navSeq`) it animates a hidden
/// value with the move's own animation, and keeps the time of each frame SwiftUI makes for it.
/// It asks for no frame rate of its own, so it does not change what it measures. LIMIT: these
/// are the frames SwiftUI makes for the move, not the frames the screen showed; a frame that
/// the render server drops later is still counted. It draws nothing (no size, no offset), is
/// not in the accessibility tree, and runs only while a move runs.
struct MoveProbe: View {
    let seq: Int
    let name: String
    let animation: Animation?
    /// The animation's length in seconds (CLA-364: the request's cap).
    let length: Double
    /// Move-120 plan 3: the move takes its place from the phone's clock (the line says "clocked yes").
    var clocked = false
    /// CLA-375: the move's curve over its time (`PocketScreen.moveCurve`; nil is linear), to undo
    /// it at SwiftUI's first animated frame for the move clock's start.
    var curve: UnitCurve? = nil
    let report: @MainActor @Sendable (_ name: String, _ times: [Double], _ request: FrameRateRequest.MoveReport?) -> Void
    @Environment(\.frameRateRequests) private var requests
    @Environment(\.moveDriver) private var moveDriver  // CLA-375: its move starts at the first frame
    @State private var value = 0.0
    @State private var recorder = Recorder()

    var body: some View {
        Tick(value: value, recorder: recorder)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
            .onChange(of: seq) {
                // A move that has not ended yet ends here, with the frames it has: two moves
                // never share a line.
                let interrupted = recorder.finish(report, requests)
                guard let animation else {
                    value = Double(seq)  // no move (Reduce Motion): no line, no request
                    return
                }
                let seq = seq
                // CLA-375: SwiftUI's first animated frame starts the move clock's pending move.
                var first: (@MainActor @Sendable (_ part: Double, _ at: Double) -> Void)?
                if let moveDriver {
                    let curve = curve
                    first = { f, at in moveDriver.started(seq: seq, at: at, part: curve?.inverse.value(at: f) ?? f) }
                }
                recorder.start(name, seq: seq, from: recorder.baseline(interrupted: interrupted, model: value),
                               first: first)
                requests?.moveBegan(seq: seq, length: length, clocked: clocked)
                withAnimation(animation, completionCriteria: .logicallyComplete) {
                    value = Double(seq)
                } completion: { [recorder, report, requests] in
                    recorder.finish(report, requests, seq: seq)
                }
            }
    }

    /// The hidden value: SwiftUI asks for its body once per frame of the animation.
    private struct Tick: View, Animatable {
        var value: Double
        let recorder: Recorder

        // `Animatable` is nonisolated while `View` is on the main actor. `value` is a plain
        // Double in a value type, so reading and writing it from any isolation is safe.
        nonisolated var animatableData: Double {
            get { value }
            set { value = newValue }
        }

        var body: some View {
            recorder.tick(value)
            return Color.clear.frame(width: 0, height: 0)
        }
    }

    /// The frame times of the move that runs now.
    @MainActor final class Recorder {
        private var name = "", seq = -1, on = false
        private var times: [Double] = []
        private var last: Double?
        /// CLA-375: the value the move animates from, and the call for its first animated frame
        /// (with the part of the animation done then, 0...1, and its time), once.
        private var from = 0.0
        private var first: (@MainActor @Sendable (_ part: Double, _ at: Double) -> Void)?

        func start(_ name: String, seq: Int, from: Double = 0,
                   first: (@MainActor @Sendable (_ part: Double, _ at: Double) -> Void)? = nil) {
            (self.name, self.seq, on, times) = (name, seq, true, [])
            (self.from, self.first) = (from, first)
        }

        /// One frame, only when the value moved: a body asked again in the same frame does not count.
        func tick(_ value: Double) {
            guard on, value != last else { return }
            last = value
            let now = CACurrentMediaTime()
            times.append(now)
            if let first, let part = Self.part(value, from: from, to: Double(seq)), part > 0 {
                self.first = nil
                // Not inside this body: the driver is observed. The time is this frame's.
                Task { @MainActor in first(part, now) }
            }
        }

        /// CLA-375: where the next move's value starts. After a move that ended, the model value
        /// (the frames after its logical end are not kept). When a running move was cut off, the
        /// value drawn last: the model value is already that move's end, so the new move's
        /// frames below it would count as no part at all.
        func baseline(interrupted: Bool, model: Double) -> Double {
            interrupted ? (last ?? model) : model
        }

        /// CLA-375: how far the animated value is from `from` to `to`, 0...1; nil with no way.
        nonisolated static func part(_ value: Double, from: Double, to: Double) -> Double? {
            guard to != from else { return nil }
            return min(max((value - from) / (to - from), 0), 1)
        }

        /// Ends the move and reports it. With `seq`, only if that move still runs. True when a
        /// move ended here.
        @discardableResult
        func finish(_ report: @MainActor (_ name: String, _ times: [Double], _ request: FrameRateRequest.MoveReport?) -> Void,
                    _ requests: FrameRateRequests?, seq: Int? = nil) -> Bool {
            guard on, seq == nil || seq == self.seq else { return false }
            on = false
            report(name, times, requests?.moveEnded(seq: self.seq))
            return true
        }
    }
}
