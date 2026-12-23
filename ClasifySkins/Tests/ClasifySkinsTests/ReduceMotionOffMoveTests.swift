import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-394: on Jason's iPad, Reduce Motion was on when the app started and was turned off while
/// it ran. For the rest of the session the whole-screen moves and the doors did not slide (screens
/// at their rest places, a fade), while the move lines said "clocked yes". Cause (proven on the CI
/// Mac, whose system Reduce Motion is on): SwiftUI swaps a transition with motion for a fade while
/// the system's Reduce Motion is on, so no `ClockedSide` ran; the clocked transitions now say they
/// have no motion (`ClockedTransition`). These tests draw the phone's `PocketScreen` in a real window with a move
/// clock, turn Reduce Motion on and off on the live view (`reduceMotionOverride`: SwiftUI's own
/// value is read-only), then make whole-screen moves and read where they are drawn while the clock
/// runs: the sides `ScreenMove` drew (the move trace's `drawn`) and, for a push, the move marker's
/// place in the window's picture.
@MainActor @Suite(.serialized) struct ReduceMotionOffMoveTests {
    final class Model: ObservableObject {
        @Published var state: AppState
        @Published var reduceMotion: Bool
        init(state: AppState, reduceMotion: Bool) {
            self.state = state
            self.reduceMotion = reduceMotion
        }
    }

    /// The sides `ScreenMove` drew, with the time.
    @MainActor final class Drawn {
        var sides: [(time: Double, name: String, side: Double)] = []
    }

    struct Scene: View {
        @ObservedObject var model: Model
        let driver: MoveDriver
        let trace: MoveTraceSink
        var body: some View {
            PocketScreen(state: model.state, bezel: false)
                .background { SystemProbe() }
                .environment(\.pocketMeasures, ReduceMotionOffMoveTests.measures)
                .environment(\.moveDriver, driver)
                .environment(\.moveTrace, trace)
                .environment(\.moveMarker, { AnyView(Color(red: 1, green: 0, blue: 0)) })
                .environment(\.reduceMotionOverride, model.reduceMotion)
                .frame(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight, alignment: .topLeading)
                .clipped()
        }
    }

    /// The system's Reduce Motion where `PocketScreen` reads it: the proof needs it on (the CI Mac).
    @MainActor static var systemReduceMotion: Bool?
    struct SystemProbe: View {
        @Environment(\.accessibilityReduceMotion) private var system
        var body: some View {
            let _ = ReduceMotionOffMoveTests.see(system)
            Color.clear
        }
    }
    static func see(_ system: Bool) { systemReduceMotion = system }

    static var size: CGSize { CGSize(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight) }

    /// The phone's measures with a slow push: the phone's curve over `slowPush` seconds. Why (set
    /// #1263, Mac run of 249c758): a clocked side takes its place from the move clock, which the
    /// test steps (`stepped`), but it is drawn part way only while SwiftUI's own animation of its
    /// `moving` runs (`ClockedSide.place`: at rest when `moving` is 0), and that animation runs on
    /// the wall clock. With the main thread shared with the @MainActor snapshot suites, the window
    /// reads came 70-200 ms apart, so the 0.28 s animation ended after 2 or 3 reads: the control
    /// push drew 9 sides part way but only one read showed its marker, and the failing push drew 2
    /// and no read showed one. Over 1.2 s, SwiftUI's animation spans 6 or more reads at that load,
    /// and the stepped clock keeps each read part way. The doors keep their own times (only their
    /// drawn sides are checked).
    static let slowPush = 1.2
    static var measures: PocketMeasures {
        var m = PocketMeasures.phone
        m.push = PushTiming(time: slowPush, curve: PushTiming.phone.curve)
        return m
    }
    /// After a move: until a slow push's SwiftUI animation has ended, whatever the load.
    static var settle: Double { slowPush + 0.2 }

    static func at(_ screens: [Screen]) -> AppState {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        s.stack = screens.map { Frame(screen: $0) }
        return s
    }

    /// A screen change as the reducer makes it (`Reducer`: `navSeq`, `wholeSeq`, `navMove`).
    static func go(_ s: AppState, to screens: [Screen]) -> AppState {
        var s = s
        let before = s.top.screen, count = s.stack.count
        s.stack = screens.map { Frame(screen: $0) }
        s.navSeq += 1
        s.navForward = s.stack.count >= count
        let whole = s.isHalf(before) != s.isHalf(s.top.screen)
        if whole {
            s.wholeSeq += 1
            s.wholeCame = s.navSeq
        }
        s.navMove = AppState.move(between: before, and: s.top.screen, whole: whole)
        return s
    }

    /// The x of each move marker (a red pixel) in the window's picture, in points.
    static func markers(_ image: CGImage) -> [Double] {
        let width = image.width, height = image.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let ctx = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        ctx?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let scale = Double(width) / size.width
        var xs: Set<Int> = []
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                // Red, also when a part-way place blends the 1 point marker with its neighbors.
                if Int(bytes[i]) - Int(max(bytes[i + 1], bytes[i + 2])) > 60 { xs.insert(x) }
            }
        }
        return xs.sorted().map { Double($0) / scale }
    }

    /// One window with the scene, its clock and its trace.
    @MainActor final class Rig {
        let model: Model
        let driver = MoveDriver()
        let drawn: Drawn
        let window: NSWindow
        let start: Double

        init(_ state: AppState, reduceMotion: Bool) {
            model = Model(state: state, reduceMotion: reduceMotion)
            let drawn = Drawn(), start = CACurrentMediaTime()
            self.drawn = drawn
            self.start = start
            let trace = MoveTraceSink(began: { _, _, _, _ in },
                                      side: { _ in },
                                      drawn: { name, side in drawn.sides.append((CACurrentMediaTime() - start, name, side)) })
            window = NSWindow(contentRect: CGRect(origin: CGPoint(x: 100, y: 100), size: ReduceMotionOffMoveTests.size),
                              styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: Scene(model: model, driver: driver, trace: trace))
            window.contentView?.wantsLayer = true
            window.orderFrontRegardless()
        }

        func close() {
            window.orderOut(nil)
            window.close()
        }

        var now: Double { CACurrentMediaTime() - start }

        /// Ticks the clock at about 60 Hz for `seconds`; returns the marker reads if asked.
        func run(_ seconds: Double, read: Bool = false) async throws -> [(time: Double, markers: [Double])] {
            let end = now + seconds
            var reads: [(time: Double, markers: [Double])] = []
            while now < end {
                driver.tick(at: CACurrentMediaTime())
                try await BrightnessFadeTests.wait(1.0 / 60)
                if read, let image = CoverEdgeTests.windowImage(window) {
                    reads.append((now, ReduceMotionOffMoveTests.markers(image)))
                }
            }
            return reads
        }

        /// The move `seq` on a stepped clock: from its begin (`MoveDriver.begin`, at the time the
        /// screen gave it), `steps` ticks of exactly 1/60 s, one window read each. The ticks wait
        /// as `run` does, but the move's time no longer follows the wall clock: the main thread
        /// is shared with the @MainActor snapshot suites that run at the same time, and on the Mac
        /// runs of e6392f0 and main 12925aa the reads came 70-110 ms apart, so a push was drawn
        /// only near its ends (sides 0.02 / 0.09 between them, set #1258). Each step is now one
        /// frame of the move, whatever the load. No begin (our Reduce Motion: no animated move):
        /// the wall clock, as before.
        func stepped(_ seq: Int, steps: Int = 48) async throws -> [(time: Double, markers: [Double])] {
            var reads: [(time: Double, markers: [Double])] = []
            var clock: Double?
            for _ in 0..<steps {
                if clock == nil, let begun = driver.moves.first(where: { $0.seq == seq }) {
                    clock = max(begun.start, driver.now)  // a wall-clock tick may already be past its begin
                } else if let c = clock {
                    clock = c + 1.0 / 60
                }
                driver.tick(at: clock ?? CACurrentMediaTime())
                try await BrightnessFadeTests.wait(1.0 / 60)
                if let image = CoverEdgeTests.windowImage(window) {
                    reads.append((now, ReduceMotionOffMoveTests.markers(image)))
                }
            }
            return reads
        }

        /// One move to `screens`, read for 48 steps of 1/60 s (`stepped`): the sides drawn in that
        /// time (sides at their rest places, 0 and +-1, are left out) and the marker reads.
        func move(to screens: [Screen], _ what: String) async throws -> (between: [Double], markers: [[Double]]) {
            let from = now
            model.state = ReduceMotionOffMoveTests.go(model.state, to: screens)
            let reads = try await stepped(model.state.navSeq)
            let sides = drawn.sides.filter { $0.time >= from }.map(\.side)
            let between = sides.filter { abs($0) > 0.02 && abs(abs($0) - 1) > 0.02 }
            print("CLA-394 \(what) (system Reduce Motion \(ReduceMotionOffMoveTests.systemReduceMotion.map(String.init) ?? "-")): \(sides.count) sides drawn, \(between.count) between their ends: "
                  + between.prefix(12).map { String(format: "%.2f", $0) }.joined(separator: " ")
                  + "; markers " + reads.map { String(format: "%.3f: ", $0.time) + $0.markers.map { String(format: "%.0f", $0) }.joined(separator: " ") }
                    .joined(separator: "; "))
            return (between, reads.map(\.markers))
        }
    }

    /// A marker drawn between the screen's left edge and the window's right edge: a push part way.
    static func midway(_ markers: [[Double]]) -> Bool {
        markers.contains { $0.contains { $0 > 10 && $0 < size.width - 10 } }
    }

    /// The push to Settings, the pop to the main menu and the doors to Cover Flow, each drawn part way.
    static func expectMoves(_ rig: Rig, _ name: String) async throws {
        let push = try await rig.move(to: [.main, .settings], "\(name) push")
        #expect(!push.between.isEmpty, "\(name): the push drew no side between its ends")
        #expect(midway(push.markers), "\(name): no marker part way in the push")
        _ = try await rig.run(Self.settle)
        let pop = try await rig.move(to: [.main], "\(name) pop")
        #expect(!pop.between.isEmpty, "\(name): the pop drew no side between its ends")
        _ = try await rig.run(Self.settle)
        let doors = try await rig.move(to: [.main, .coverFlow], "\(name) doors")
        #expect(!doors.between.isEmpty, "\(name): the doors drew no side between their ends")
    }

    /// The seam changes nothing in the app: with no override, Reduce Motion is the system's.
    @Test func withNoOverrideReduceMotionIsTheSystems() {
        #expect(EnvironmentValues().reduceMotionOverride == nil)
        #expect(PocketScreen.reduceMotion(system: true, override: nil))
        #expect(!PocketScreen.reduceMotion(system: false, override: nil))
        #expect(PocketScreen.reduceMotion(system: false, override: true))
    }

    /// Our Reduce Motion on: no clocked side is drawn part way and no screen slides (the moves use
    /// `.identity`, as built), so a transition with no motion cannot show motion to these people.
    @Test func ourReduceMotionOnDrawsNoMove() async throws {
        let rig = Rig(Self.at([.main]), reduceMotion: true)
        defer { rig.close() }
        _ = try await rig.run(1.0)
        let push = try await rig.move(to: [.main, .settings], "reduce motion on push")
        #expect(push.between.isEmpty, "reduce motion on: the push drew sides part way: \(push.between)")
        #expect(!Self.midway(push.markers), "reduce motion on: a marker part way in the push")
        _ = try await rig.run(Self.settle)
        let doors = try await rig.move(to: [.main], "reduce motion on pop")
        #expect(doors.between.isEmpty, "reduce motion on: the pop drew sides part way")
        _ = try await rig.run(Self.settle)
        let open = try await rig.move(to: [.main, .coverFlow], "reduce motion on doors")
        #expect(open.between.isEmpty, "reduce motion on: the doors drew sides part way")
    }

    /// Control: Reduce Motion off all along.
    @Test func movesSlideWithReduceMotionOff() async throws {
        let rig = Rig(Self.at([.main]), reduceMotion: false)
        defer { rig.close() }
        _ = try await rig.run(1.0)
        try await Self.expectMoves(rig, "control")
    }

    /// Reduce Motion on at start, one screen change under it (the main menu comes in with the
    /// `.identity` transition), then off on the live view.
    @Test func movesSlideAfterReduceMotionGoesOff() async throws {
        let rig = Rig(Self.at([.main, .settings]), reduceMotion: true)
        defer { rig.close() }
        _ = try await rig.run(1.0)
        rig.model.state = Self.go(rig.model.state, to: [.main])
        _ = try await rig.run(0.5)
        rig.model.reduceMotion = false
        _ = try await rig.run(0.5)
        try await Self.expectMoves(rig, "on then off")
    }

    /// Reduce Motion goes on and off again while a push is in flight.
    @Test func movesSlideAfterReduceMotionFlipsDuringAMove() async throws {
        let rig = Rig(Self.at([.main]), reduceMotion: false)
        defer { rig.close() }
        _ = try await rig.run(1.0)
        rig.model.state = Self.go(rig.model.state, to: [.main, .settings])
        _ = try await rig.run(0.08)
        rig.model.reduceMotion = true
        _ = try await rig.run(0.08)
        rig.model.reduceMotion = false
        _ = try await rig.run(Self.settle)
        let pop = try await rig.move(to: [.main], "flip in flight pop")
        #expect(!pop.between.isEmpty, "flip in flight: the pop drew no side between its ends")
        _ = try await rig.run(Self.settle)
        try await Self.expectMoves(rig, "flip in flight")
    }
}
