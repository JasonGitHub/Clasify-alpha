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

/// Move-120 plan 3, the window tests. `ImageRenderer` draws only the end of a move, so these
/// draw in a real window and read back what Core Animation shows (`CoverEdgeTests.windowImage`).
@MainActor @Suite(.serialized) struct MoveDriverWindowTests {
    final class Model: ObservableObject {
        @Published var seq = 1
    }

    /// Two screens 300 x 60: red for an odd move, blue for an even one, sliding as the content
    /// does (`PocketScreen.slide`), with or without the clock.
    struct Scene: View {
        @ObservedObject var model: Model
        let driver: MoveDriver?
        let animation: Animation
        var body: some View {
            ZStack(alignment: .leading) {
                (model.seq % 2 == 1 ? Color(red: 1, green: 0, blue: 0) : Color(red: 0, green: 0, blue: 1))
                    .frame(width: Self.width, height: 60)
                    .id(model.seq)
                    .transition(driver == nil ? Self.today : ClockedSide.transition(.push, seq: model.seq))
            }
            .frame(width: Self.width, height: 60, alignment: .leading)
            .clipped()
            .background(Color.white)
            .environment(\.navForward, true)
            .environment(\.moveDriver, driver)
            .animation(animation, value: model.seq)
        }

        static let width: CGFloat = 300
        /// `PocketScreen.slide` without the clock.
        static var today: AnyTransition {
            .asymmetric(insertion: .modifier(active: Push(side: 1), identity: Push(side: 0)),
                        removal: .modifier(active: Push(side: -1), identity: Push(side: 0)))
        }
    }

    static func window(_ view: some View) -> NSWindow {
        let window = NSWindow(contentRect: CGRect(x: 100, y: 100, width: Scene.width, height: 60), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        window.orderFrontRegardless()
        return window
    }

    /// Where red and blue are on the window's middle row, in points: the first and last column
    /// of each (nil: none).
    struct Row {
        var red: ClosedRange<Double>?
        var blue: ClosedRange<Double>?
    }

    static func row(_ window: NSWindow) throws -> Row {
        let image = try #require(CoverEdgeTests.windowImage(window), "no window picture")
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = try #require(CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let scale = Double(w) / Double(Scene.width)
        var reds: [Int] = [], blues: [Int] = []
        let y = h / 2
        for x in 0..<w {
            let i = (y * w + x) * 4
            let r = Int(bytes[i]), g = Int(bytes[i + 1]), b = Int(bytes[i + 2])
            if r > 200, g < 80, b < 80 { reds.append(x) }
            if b > 200, r < 80, g < 80 { blues.append(x) }
        }
        func range(_ xs: [Int]) -> ClosedRange<Double>? {
            guard let a = xs.min(), let b = xs.max() else { return nil }
            return Double(a) / scale...Double(b + 1) / scale
        }
        return Row(red: range(reds), blue: range(blues))
    }

    static func wait(_ seconds: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }

    /// P1, the gate (CTO): the screen that LEAVES is a view SwiftUI already took away; it must
    /// still follow the clock on each tick, as the one that comes in does. The SwiftUI animation
    /// here lasts 30 s, so it barely moves: every place seen comes from the clock.
    @Test func bothScreensFollowTheClockStepByStep() async throws {
        let model = Model()
        let driver = MoveDriver()
        let window = Self.window(Scene(model: model, driver: driver, animation: .linear(duration: 30)))
        defer { window.orderOut(nil); window.close() }
        try await Self.wait(1)
        let start = try Self.row(window)
        #expect(start.red == 0...300)
        #expect(start.blue == nil)

        model.seq = 2
        try await Self.wait(0.3)
        let before = try Self.row(window)  // the move has not begun on the clock: nothing moved
        #expect(before.red == 0...300, "red \(String(describing: before.red))")
        #expect(before.blue == nil, "blue \(String(describing: before.blue))")

        driver.begin(seq: 2, length: 1, curve: nil, at: 0)
        for t in [0.25, 0.5, 0.75] {
            driver.tick(at: t)
            try await Self.wait(0.3)
            let row = try Self.row(window)
            let edge = 300 * (1 - t)  // linear: the leaving screen's right edge = the coming one's left
            let red = try #require(row.red, "the leaving screen is gone at \(t)")
            let blue = try #require(row.blue, "the coming screen is not shown at \(t)")
            #expect(abs(red.upperBound - edge) <= 1, "leaving at \(t): \(red)")
            #expect(red.lowerBound <= 1, "leaving at \(t): \(red)")
            #expect(abs(blue.lowerBound - edge) <= 1, "coming at \(t): \(blue)")
            #expect(blue.upperBound >= 299, "coming at \(t): \(blue)")
        }
        driver.finish()
        try await Self.wait(0.3)
        let end = try Self.row(window)
        #expect(end.blue == 0...300, "end blue \(String(describing: end.blue))")
        #expect(end.red == nil, "end red \(String(describing: end.red))")
    }

    /// P2 (CTO: as SwiftUI draws it): today's push curve, run by SwiftUI itself in a window and
    /// stretched to 3 s so the read times matter little, lands where the clock's curve
    /// (`PocketScreen.curve`, `UnitCurve`) says, within 6 points of 300 at each read.
    @Test func swiftUIsOwnPushFollowsTheClocksCurve() async throws {
        let push = PushTiming.phone
        let length = 3.0
        let model = Model()
        let animation = Animation.timingCurve(push.curve[0], push.curve[1], push.curve[2], push.curve[3], duration: length)
        let window = Self.window(Scene(model: model, driver: nil, animation: animation))
        defer { window.orderOut(nil); window.close() }
        try await Self.wait(1)
        let clock = ContinuousClock()
        model.seq = 2
        let start = clock.now
        let curve = PocketScreen.curve(push)
        var reads = 0
        func seconds() -> Double {
            let since = clock.now - start
            return Double(since.components.seconds) + Double(since.components.attoseconds) / 1e18
        }
        while true {
            try await Self.wait(0.25)
            let before = seconds()
            if before > length - 0.3 { break }
            let row = try Self.row(window)
            let after = seconds()
            guard let blue = row.blue else { continue }
            // The picture was taken between `before` and `after`; a frame (1/60 s) either side.
            let low = 300 * (1 - curve.value(at: min(1, (after + 0.02) / length)))
            let high = 300 * (1 - curve.value(at: max(0, (before - 0.02) / length)))
            #expect(blue.lowerBound >= low - 6 && blue.lowerBound <= high + 6,
                    "at \(before)...\(after) s: \(blue.lowerBound), curve \(low)...\(high)")
            reads += 1
        }
        #expect(reads >= 5)
    }
}
