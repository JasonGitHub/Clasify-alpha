import AppKit
import Combine
import SwiftUI
import Testing

@testable import ClasifySkins

/// Move-120 plan 3 (CTO-approved 12-19): screen moves can take their place from the phone's own
/// 120 Hz clock (`MoveDriver`) instead of a SwiftUI animation, which the phone draws at 60 Hz.
@MainActor @Suite struct MoveDriverTests {
    @Test func aComingScreenWaitsForItsMoveAndEndsAtItsEnd() {
        let d = MoveDriver()
        #expect(d.progress(entering: 5) == 0)  // its move has not begun yet: still at the start
        d.begin(seq: 5, length: 0.4, curve: nil, at: 10)
        #expect(d.progress(entering: 5) == 0)
        d.tick(at: 10.1)
        #expect(abs(d.progress(entering: 5) - 0.25) < 1e-9)
        d.tick(at: 10.05)  // a late, older time never moves it back
        #expect(abs(d.progress(entering: 5) - 0.25) < 1e-9)
        d.tick(at: 11)
        #expect(d.progress(entering: 5) == 1)
    }

    @Test func aLeavingScreenFollowsTheFirstMoveAfterIt() {
        let d = MoveDriver()
        #expect(d.progress(leaving: 4) == 0)  // the move that takes it away has not begun
        d.begin(seq: 5, length: 0.4, curve: nil, at: 10)
        d.tick(at: 10.2)
        #expect(abs(d.progress(leaving: 4) - 0.5) < 1e-9)
        // A newer move begins before the old one ends: the screen that left with move 5 keeps
        // move 5's time; the screen of move 5 now leaves with move 6, from its start.
        d.begin(seq: 6, length: 0.4, curve: nil, at: 10.2)
        d.tick(at: 10.3)
        #expect(abs(d.progress(leaving: 4) - 0.75) < 1e-9)
        #expect(abs(d.progress(leaving: 5) - 0.25) < 1e-9)
        #expect(abs(d.progress(entering: 6) - 0.25) < 1e-9)
    }

    @Test func finishPutsEveryMoveAtItsEnd() {
        let d = MoveDriver()
        d.begin(seq: 1, length: 0.28, curve: PocketScreen.curve(.phone), at: 3)
        d.finish()  // no tick came at all (the link stopped, the app left): never stuck part way
        #expect(d.progress(entering: 1) == 1)
        #expect(d.progress(leaving: 0) == 1)
    }

    @Test func onlyTheLastFewMovesAreKept() {
        let d = MoveDriver()
        for seq in 1...20 { d.begin(seq: seq, length: 0.28, curve: nil, at: Double(seq)) }
        #expect(d.moves.count == MoveDriver.keep)
        #expect(d.progress(entering: 2) == 1)  // long gone: home
    }

    /// P2: the clocked push uses SwiftUI's own curve type with today's numbers, and it agrees
    /// with the push's curve (`PushTiming.progress`) within 0.25 pt on a Pro Max (430 pt wide)
    /// at every 1/240 s.
    @Test func theClockedPushIsTodaysCurve() {
        let push = PushTiming.phone
        let curve = PocketScreen.curve(push)
        let d = MoveDriver()
        d.begin(seq: 1, length: push.time, curve: curve, at: 0)
        var worst = 0.0
        for i in 0...Int(push.time * 240) {
            let t = Double(i) / 240
            d.tick(at: t)
            let clocked = ClockedSide.side(progress: d.progress(entering: 1), from: 1, to: 0)
            let today = 1 - push.progress(at: t)
            worst = max(worst, abs(clocked - today) * 430)
        }
        #expect(worst < 0.25, "worst \(worst) pt")
    }

    /// P2: the doors' time is linear in the clock, as their SwiftUI animation (`.linear`), and
    /// `DoorsStage` shapes it the same way at every 1/240 s.
    @Test func theClockedDoorsAreTodaysStages() {
        for forward in [true, false] {
            let length = forward ? DoorsStage.openTime : DoorsStage.closeTime
            let d = MoveDriver()
            d.begin(seq: 1, length: length, curve: nil, at: 0)
            for i in 0..<Int((length * 240).rounded()) {  // the end itself: `finish` and the tests above
                let t = Double(i) / 240
                d.tick(at: t)
                let coming = ClockedSide.side(progress: d.progress(entering: 1), from: 1, to: 0)
                let going = ClockedSide.side(progress: d.progress(leaving: 0), from: 0, to: -1)
                #expect(Self.close(DoorsStage(side: coming, forward: forward), DoorsStage(side: 1 - t / length, forward: forward)))
                #expect(Self.close(DoorsStage(side: going, forward: forward), DoorsStage(side: -t / length, forward: forward)))
            }
        }
    }
}

extension MoveDriverTests {
    static func close(_ a: DoorsStage, _ b: DoorsStage) -> Bool {
        abs(a.open - b.open) < 1e-9 && abs(a.headerY - b.headerY) < 1e-9 && abs(a.names - b.names) < 1e-9
    }
}

/// Move-120 plan 3, the window tests. `ImageRenderer` draws only the end of a move, so these draw
/// in a real window. Run 50432817446 showed that the window picture (`CoverEdgeTests.windowImage`)
/// gave SwiftUI's own push at its END place all the way through, and the P1 test took 479 s. So
/// each step now reads three ways and prints one "MOVE120" line: the window picture, the hosting
/// view drawn into a bitmap (`cacheDisplay`, the views' current values), and the Core Animation
/// layers of the two screens (each layer's model and presentation frame). Every test has a time
/// limit, and each step prints before it runs, so a hang names its step.
// No time limit: the main thread is held by other suites for minutes
// (CI 9f30323: not one answer in 300 s), and that wait runs beside them,
// not after them. The watchdog below ends a real hang.
@MainActor @Suite(.serialized) struct MoveDriverWindowTests {
    final class Model: ObservableObject {
        @Published var seq = 1
    }

    static let width: CGFloat = 300
    static let height: CGFloat = 60
    static let red = Color(red: 1, green: 0, blue: 0)
    static let blue = Color(red: 0, green: 0, blue: 1)

    /// Two screens 300 x 60: red for an odd move, blue for an even one, sliding as the content
    /// does (`PocketScreen.slide`), with or without the clock.
    struct Scene: View {
        @ObservedObject var model: Model
        let driver: MoveDriver?
        let animation: Animation
        var body: some View {
            ZStack(alignment: .leading) {
                (model.seq % 2 == 1 ? MoveDriverWindowTests.red : MoveDriverWindowTests.blue)
                    .frame(width: MoveDriverWindowTests.width, height: MoveDriverWindowTests.height)
                    .id(model.seq)
                    .transition(driver == nil ? Self.today : ClockedSide.transition(.push, seq: model.seq))
            }
            .frame(width: MoveDriverWindowTests.width, height: MoveDriverWindowTests.height, alignment: .leading)
            .clipped()
            .background(Color.white)
            .environment(\.navForward, true)
            .modifier(MoveClockEnvironment(driver: driver))
            .environment(\.moveDriver, driver)
            .animation(animation, value: model.seq)
        }

        /// `PocketScreen.slide` without the clock.
        static var today: AnyTransition {
            .asymmetric(insertion: .modifier(active: Push(side: 1), identity: Push(side: 0)),
                        removal: .modifier(active: Push(side: -1), identity: Push(side: 0)))
        }
    }

    /// (a) A plain view the clock moves, with no transition: a red block 100 wide at x = now x 100.
    struct Plain: View {
        let driver: MoveDriver
        var body: some View {
            ZStack(alignment: .leading) {
                MoveDriverWindowTests.red.frame(width: 100, height: MoveDriverWindowTests.height)
                    .offset(x: driver.now * 100)
            }
            .frame(width: MoveDriverWindowTests.width, height: MoveDriverWindowTests.height, alignment: .leading)
            .clipped()
            .background(Color.white)
        }
    }

    static func window(_ view: some View) -> NSWindow {
        let window = NSWindow(contentRect: CGRect(x: 100, y: 100, width: width, height: height), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        window.orderFrontRegardless()
        return window
    }

    /// Where red and blue are on a picture's middle row, in points (nil: none).
    struct Row: CustomStringConvertible {
        var red: ClosedRange<Double>?
        var blue: ClosedRange<Double>?
        var description: String {
            func f(_ r: ClosedRange<Double>?) -> String { r.map { "\(Int($0.lowerBound.rounded()))-\(Int($0.upperBound.rounded()))" } ?? "none" }
            return "red \(f(red)) blue \(f(blue))"
        }
    }

    static func row(_ image: CGImage) -> Row {
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return Row() }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let scale = Double(w) / Double(width)
        var reds: [Int] = [], blues: [Int] = []
        let y = h / 2
        for x in 0..<w {
            let i = (y * w + x) * 4
            let r = Int(bytes[i]), g = Int(bytes[i + 1]), b = Int(bytes[i + 2])
            if r > 150, g < 100, b < 100 { reds.append(x) }
            if b > 150, r < 100, g < 100 { blues.append(x) }
        }
        let samples = [0, w / 4, w / 2, 3 * w / 4, w - 1].map { x -> String in
            let i = (y * w + x) * 4
            return "\(bytes[i]),\(bytes[i + 1]),\(bytes[i + 2])"
        }
        print("MOVE120   row colours at 0, 1/4, 1/2, 3/4, end: \(samples.joined(separator: " | "))")
        func range(_ xs: [Int]) -> ClosedRange<Double>? {
            guard let a = xs.min(), let b = xs.max() else { return nil }
            return Double(a) / scale...Double(b + 1) / scale
        }
        return Row(red: range(reds), blue: range(blues))
    }

    /// One step's three reads.
    struct Reads {
        var picture: Row
        var drawn: Row
        /// The x of each layer 300 x 60 or 100 x 60 (the screens, the plain block): model / shown.
        var layers: [(model: Double, shown: Double)]
        var line: String {
            let l = layers.map { "\(Int($0.model.rounded()))/\(Int($0.shown.rounded()))" }.joined(separator: " ")
            return "picture [\(picture)] drawn [\(drawn)] layers model/shown [\(l)]"
        }
    }

    static func reads(_ window: NSWindow, step: String) throws -> Reads {
        Watchdog.shared.step("\(step): reading")
        let image = try #require(CoverEdgeTests.windowImage(window), "no window picture at \(step)")
        let view = try #require(window.contentView)
        view.layoutSubtreeIfNeeded()
        let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        let drawn = rep.cgImage.map(row) ?? Row()
        var layers: [(Double, Double)] = []
        if let root = view.layer {
            let shownRoot = root.presentation() ?? root
            func walk(_ layer: CALayer) {
                let frame = layer.convert(layer.bounds, to: root)
                if abs(frame.height - height) < 1, (abs(frame.width - width) < 1 || abs(frame.width - 100) < 1) {
                    let shown = layer.presentation() ?? layer
                    layers.append((Double(frame.minX), Double(shown.convert(shown.bounds, to: shownRoot).minX)))
                }
                layer.sublayers?.forEach(walk)
            }
            walk(root)
        }
        let r = Reads(picture: row(image), drawn: drawn, layers: layers)
        print("MOVE120 \(step): \(r.line)")
        return r
    }

    static func wait(_ seconds: Double, _ step: String) async throws {
        Watchdog.shared.step("\(step): wait \(seconds) s")
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        Watchdog.shared.step("\(step): waited")
    }

    /// True when `range` starts (or ends) at `x` within 1 pt.
    static func at(_ x: Double, _ range: ClosedRange<Double>?, end: Bool = false) -> Bool {
        guard let range else { return false }
        return abs((end ? range.upperBound : range.lowerBound) - x) <= 1
    }

    /// (a) Can these reads see a change made on a clock tick at all? A plain view, no transition.
    @Test func theHarnessSeesAPlainClockedView() async throws {
        Watchdog.shared.start()
        defer { Watchdog.shared.stop() }
        let driver = MoveDriver()
        Watchdog.shared.step("plain: window")
        let window = Self.window(Plain(driver: driver))
        defer { window.orderOut(nil); window.close() }
        try await Self.wait(1, "plain start")
        let start = try Self.reads(window, step: "plain t=0")
        Watchdog.shared.step("plain: tick")
        driver.tick(at: 1)
        try await Self.wait(0.2, "plain t=1")
        let one = try Self.reads(window, step: "plain t=1")
        let picture = Self.at(0, start.picture.red) && Self.at(100, one.picture.red)
        let drawn = Self.at(0, start.drawn.red) && Self.at(100, one.drawn.red)
        let layers = one.layers.contains { abs($0.shown - 100) <= 1 }
        print("MOVE120 RESULT plain clocked view seen: picture \(picture ? "yes" : "no"), drawn \(drawn ? "yes" : "no"), layers \(layers ? "yes" : "no")")
        #expect(picture || drawn || layers, "no read sees a tick")
    }

    /// P1, the gate (CTO): the screen that LEAVES is a view SwiftUI already took away; it must
    /// still follow the clock on each tick, as the one that comes in does. The SwiftUI animation
    /// here lasts 30 s, so it barely moves: every place seen comes from the clock. Each read way
    /// is judged on its own; the result line says which ways saw the screens follow.
    @Test func bothScreensFollowTheClockStepByStep() async throws {
        Watchdog.shared.start()
        defer { Watchdog.shared.stop() }
        let model = Model()
        let driver = MoveDriver()
        let window = Self.window(Scene(model: model, driver: driver, animation: .linear(duration: 30)))
        defer { window.orderOut(nil); window.close() }
        try await Self.wait(1, "P1 start")
        _ = try Self.reads(window, step: "P1 before the push")
        model.seq = 2
        try await Self.wait(0.3, "P1 pushed, clock not begun")
        let before = try Self.reads(window, step: "P1 pushed, clock not begun")
        driver.begin(seq: 2, length: 1, curve: nil, at: 0)
        var coming = (picture: true, drawn: true, layers: true)
        var leaving = (picture: true, drawn: true, layers: true)
        for t in [0.25, 0.5, 0.75] {
            driver.tick(at: t)
            try await Self.wait(0.3, "P1 t=\(t)")
            let r = try Self.reads(window, step: "P1 t=\(t)")
            let edge = 300 * (1 - t)  // linear: the leaving screen's right edge = the coming one's left
            coming.picture = coming.picture && Self.at(edge, r.picture.blue)
            coming.drawn = coming.drawn && Self.at(edge, r.drawn.blue)
            coming.layers = coming.layers && r.layers.contains { abs($0.shown - edge) <= 1 }
            leaving.picture = leaving.picture && Self.at(edge, r.picture.red, end: true)
            leaving.drawn = leaving.drawn && Self.at(edge, r.drawn.red, end: true)
            leaving.layers = leaving.layers && r.layers.contains { abs($0.shown - (edge - 300)) <= 1 }
        }
        driver.finish()
        try await Self.wait(0.3, "P1 finished")
        let end = try Self.reads(window, step: "P1 finished")
        func yn(_ b: Bool) -> String { b ? "yes" : "no" }
        print("MOVE120 RESULT coming screen moves: picture \(yn(coming.picture)), drawn \(yn(coming.drawn)), layers \(yn(coming.layers))")
        print("MOVE120 RESULT leaving screen moves: picture \(yn(leaving.picture)), drawn \(yn(leaving.drawn)), layers \(yn(leaving.layers))")
        #expect(before.drawn.red == 0...300 && before.drawn.blue == nil, "before: \(before.line)")
        #expect(coming.picture || coming.drawn || coming.layers, "the coming screen did not follow the clock")
        #expect(leaving.picture || leaving.drawn || leaving.layers, "the leaving screen did not follow the clock")
        #expect(end.drawn.blue == 0...300, "end: \(end.line)")
    }

    /// P2 (CTO: as SwiftUI draws it): today's push curve, run by SwiftUI itself in a window and
    /// stretched to 3 s, read from the layers' presentation (what Core Animation shows part way),
    /// lands where the clock's curve (`PocketScreen.curve`, `UnitCurve`) says, within 6 points of
    /// 300 at each read.
    @Test func swiftUIsOwnPushFollowsTheClocksCurve() async throws {
        Watchdog.shared.start()
        defer { Watchdog.shared.stop() }
        let push = PushTiming.phone
        let length = 3.0
        let model = Model()
        let animation = Animation.timingCurve(push.curve[0], push.curve[1], push.curve[2], push.curve[3], duration: length)
        let window = Self.window(Scene(model: model, driver: nil, animation: animation))
        defer { window.orderOut(nil); window.close() }
        try await Self.wait(1, "P2 start")
        let clock = ContinuousClock()
        model.seq = 2
        let start = clock.now
        let curve = PocketScreen.curve(push)
        func seconds() -> Double {
            let since = clock.now - start
            return Double(since.components.seconds) + Double(since.components.attoseconds) / 1e18
        }
        var reads = 0, onCurve = 0
        while true {
            try await Self.wait(0.25, "P2 step")
            let before = seconds()
            if before > length - 0.3 { break }
            let r = try Self.reads(window, step: "P2 at \(before) s")
            let after = seconds()
            // The coming screen: the 300-wide layer right of the leaving one.
            guard let shown = r.layers.map(\.shown).filter({ $0 > -1 }).max() else { continue }
            reads += 1
            let low = 300 * (1 - curve.value(at: min(1, (after + 0.02) / length)))
            let high = 300 * (1 - curve.value(at: max(0, (before - 0.02) / length)))
            if shown >= low - 6 && shown <= high + 6 { onCurve += 1 }
            print("MOVE120 P2 at \(before)...\(after) s: shown \(shown), curve \(low)...\(high)")
        }
        print("MOVE120 RESULT SwiftUI's own push on the clock's curve: \(onCurve) of \(reads) layer reads")
        #expect(reads >= 5, "too few layer reads: \(reads)")
        #expect(onCurve == reads)
    }
}

/// Run 50434503109: the first window test of a run hung about 8 minutes at a `Task.sleep` right
/// after a tick, and Swift Testing's time limit flagged it without stopping it. This watchdog
/// runs on its own thread: each step names itself; a step that lasts 20 s prints where it hung
/// and whether the main thread still answers, then ends the test process, so a hang costs
/// 20 s of Mac time, not 8 minutes.
final class Watchdog: @unchecked Sendable {
    // @unchecked: every field is read and written only under `lock`.
    static let shared = Watchdog()
    private let lock = NSLock()
    private var current = "none"
    private var since = Date()
    private var lastBeat = Date()
    private var running = false
    private var armed = false
    /// Seconds the step has run while the main thread answered. Time
    /// while other suites hold the main thread does not count: then our
    /// test only waits for its turn, it does not hang.
    private var freeTime: TimeInterval = 0
    static let limit: TimeInterval = 20
    /// A step that waits this long for the main thread ends the process too.
    /// Long: in CI the main thread comes free only when the other suites end.
    static let waitLimit: TimeInterval = 900

    func step(_ name: String) {
        print("MOVE120 \(name)")
        lock.lock()
        current = name
        since = Date()
        freeTime = 0
        lock.unlock()
    }

    /// After a window test: other tests run long with no steps.
    func stop() {
        lock.lock()
        armed = false
        lock.unlock()
    }

    func start() {
        lock.lock()
        defer { lock.unlock() }
        since = Date()
        freeTime = 0
        armed = true
        guard !running else { return }
        running = true
        Thread.detachNewThread { [self] in
            while true {
                Thread.sleep(forTimeInterval: 0.5)
                DispatchQueue.main.async { [self] in
                    lock.lock()
                    lastBeat = Date()
                    lock.unlock()
                }
                lock.lock()
                let name = current, long = Date().timeIntervalSince(since), beat = Date().timeIntervalSince(lastBeat)
                if beat < 1.5 { freeTime += 0.5 }
                let free = freeTime, on = armed
                lock.unlock()
                if on, free > Self.limit || long > Self.waitLimit {
                    print("MOVE120 HANG: step '\(name)' has run \(Int(long)) s, \(Int(free)) s of it with the main thread free; the main thread last answered \(String(format: "%.1f", beat)) s ago. Ending the test process.")
                    fflush(nil)
                    exit(1)
                }
            }
        }
    }
}
