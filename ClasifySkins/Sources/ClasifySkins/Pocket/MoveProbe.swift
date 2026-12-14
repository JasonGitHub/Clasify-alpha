import ClasifyCore
import QuartzCore
import SwiftUI

extension EnvironmentValues {
    /// CLA-304 (log only): the iPhone app gets each screen move's name and frame times here
    /// (`MoveFrames`). Nil on the Mac and in the tests: then no probe is drawn.
    @Entry public var moveFrames: (@MainActor @Sendable (_ name: String, _ times: [Double]) -> Void)? = nil
    /// CLA-304 120 Hz try (Jason "Ok" 20:54 JST 12-14): told true when a screen move starts and
    /// false when it ends, so the iPhone app asks the display for 120 Hz only while a move runs.
    @Entry public var moveRuns: (@MainActor @Sendable (_ running: Bool) -> Void)? = nil
}

/// CLA-304: measures one screen move. On each `seq` (`AppState.navSeq`) it animates a hidden
/// value with the move's own animation, and keeps the time of each frame SwiftUI makes for it.
/// It asks for no frame rate of its own, so it does not change what it measures. LIMIT: these
/// are the frames SwiftUI makes for the move, not the frames the screen showed; a frame that
/// the render server drops later is still counted. It draws nothing (no size, no offset), is
/// not in the accessibility tree, and runs only while a move runs.
struct MoveProbe: View {
    let seq: Int
    let name: String
    let animation: Animation?
    let report: @MainActor @Sendable (_ name: String, _ times: [Double]) -> Void
    @Environment(\.moveRuns) private var runs
    @State private var value = 0.0
    @State private var recorder = Recorder()

    var body: some View {
        Tick(value: value, recorder: recorder)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
            .onChange(of: seq) {
                // A move that has not ended yet ends here, with the frames it has: two moves
                // never share a line.
                if recorder.finish(report) { runs?(false) }
                guard let animation else {
                    value = Double(seq)  // no move (Reduce Motion): no line
                    return
                }
                recorder.start(name, seq: seq)
                runs?(true)
                let seq = seq
                withAnimation(animation, completionCriteria: .logicallyComplete) {
                    value = Double(seq)
                } completion: { [recorder, report, runs] in
                    if recorder.finish(report, seq: seq) { runs?(false) }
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

        func start(_ name: String, seq: Int) {
            (self.name, self.seq, on, times) = (name, seq, true, [])
        }

        /// One frame, only when the value moved: a body asked again in the same frame does not count.
        func tick(_ value: Double) {
            guard on, value != last else { return }
            last = value
            times.append(CACurrentMediaTime())
        }

        /// Ends the move and reports it. With `seq`, only if that move still runs. True when a
        /// move ended here.
        @discardableResult
        func finish(_ report: @MainActor (_ name: String, _ times: [Double]) -> Void, seq: Int? = nil) -> Bool {
            guard on, seq == nil || seq == self.seq else { return false }
            on = false
            report(name, times)
            return true
        }
    }
}
