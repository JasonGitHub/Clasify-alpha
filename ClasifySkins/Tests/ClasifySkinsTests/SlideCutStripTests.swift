import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// A press during a slide, in a window: what each side of the screens computes, and a film of it.
@MainActor @Suite(.serialized, .windowTurn) struct SlideCutStripTests {
    typealias Move = ReduceMotionOffMoveTests

    @MainActor final class Sides { var all: [MoveSideSample] = [] }

    struct Scene: View {
        @ObservedObject var model: Move.Model
        let driver: MoveDriver
        let art: Artwork
        let push: Double
        var sides: Sides?
        var body: some View {
            PocketScreen(state: model.state, bezel: false)
                .environment(\.pocketMeasures, measures)
                .environment(\.moveDriver, driver)
                .environment(\.artwork, art)
                .environment(\.moveTrace, sides.map { sides in
                    MoveTraceSink(began: { _, _, _, _ in }, side: { sides.all.append($0) })
                })
                .environment(\.reduceMotionOverride, false)
                .frame(width: Pocket.screenWidth, height: Move.size.height, alignment: .topLeading)
                .clipped()
        }
        private var measures: PocketMeasures {
            var m = PocketMeasures.phone
            m.push = PushTiming(time: push, curve: PushTiming.phone.curve)
            return m
        }
    }

    /// Plays `stacks`, a press each `after` seconds of a real push, `slow` times slower. `frame` gets the
    /// real time in ms at each 1/60 s of it.
    static func play(_ stacks: [[Screen]], after: Double, slow: Double, sides: Sides? = nil,
                     frame: (Int, NSWindow) -> Void) async throws {
        let cover = try #require(PocketSnapshotTests.solidImage(red: 0.35, green: 0.55, blue: 0.75))
        var state = PocketSnapshotTests().swipeLibrary().0
        state.setupDone = true
        state.stack = stacks[0].map { Frame(screen: $0) }
        let model = Move.Model(state: state, reduceMotion: false), driver = MoveDriver()
        let window = TestWindow.open(size: Move.size, Scene(model: model, driver: driver, art: Artwork { _ in cover },
                                                            push: PushTiming.phone.time * slow, sides: sides))
        defer { window.orderOut(nil); window.close() }
        for _ in 0..<60 {
            driver.tick(at: CACurrentMediaTime())
            try await BrightnessFadeTests.wait(1.0 / 120)
        }
        let begun = CACurrentMediaTime(), lead = 0.1  // the first screen rests for 0.1 s
        let end = lead + Double(stacks.count - 2) * after + PushTiming.phone.time + 0.15
        var pressed = 0
        for i in 0..<Int(end * 60) {
            let real = Double(i) / 60
            while CACurrentMediaTime() < begun + real * slow { try await BrightnessFadeTests.wait(1.0 / 120) }
            if pressed < stacks.count - 1, real >= lead + Double(pressed) * after - 1e-6 {
                pressed += 1
                model.state = Move.go(model.state, to: stacks[pressed])
                try await BrightnessFadeTests.wait(1.0 / 120)
            }
            driver.tick(at: begun + real * slow)
            try await BrightnessFadeTests.wait(1.0 / 60)
            frame(Int((real * 1000).rounded()), window)
        }
    }

    /// The screen in the middle of two slides the same way: its side that comes in and its side that
    /// goes out are both drawn, one inside the other. Together they must give what is left of the way
    /// in, less the way out, and nothing twice.
    @Test func theMiddleScreenCountsItsWayInOnce() async throws {
        let sides = Sides()
        try await Self.play([[.main], [.main, .artists], [.main, .artists, .albums]], after: 0.08, slow: 8, sides: sides) { _, _ in }
        let mid = sides.all.filter { $0.push && $0.seq == 1 && $0.moving > 0 && $0.clockSeqs.contains(2) }
        var seen: [Double: (into: MoveSideSample?, out: MoveSideSample?)] = [:]
        for s in mid {
            guard let now = s.clockNow else { continue }
            if s.entering { seen[now, default: (nil, nil)].into = s } else { seen[now, default: (nil, nil)].out = s }
        }
        let pairs = seen.sorted { $0.key < $1.key }.compactMap { p in p.value.into.flatMap { i in p.value.out.map { (i, $0) } } }
        print("slide cut sides: \(mid.filter(\.entering).count) of the side in, \(mid.filter { !$0.entering }.count) of the side out, \(pairs.count) pairs")
        #expect(pairs.count > 3, "the two sides of the middle screen are not both drawn")
        for (into, out) in pairs {
            let p1 = try #require(into.progress), p2 = try #require(out.progress)
            let drawn = into.side + out.side, right = (1 - p1) - p2
            print(String(format: "slide cut sides: way in %.3f, way out %.3f: in %.3f + out %.3f = %.3f, one strip %.3f",
                         p1, p2, into.side, out.side, drawn, right))
            #expect(abs(drawn - right) < 0.001)
        }
    }

    /// A film of a fast MENU for a person to look at: one picture for each 1/60 s of the real push.
    @Test(arguments: [0.1, 0.15, 0.2]) func aFilmOfAFastMenu(after: Double) async throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        for (name, screen) in [("playlists", Screen.playlists), ("songs", .tracks(playlist: Playlist.likedSongsID))] {
            var count = 0
            try await Self.play([[.main], [.main, screen], [.main]], after: after, slow: 14) { ms, window in
                guard let image = CoverEdgeTests.windowImage(window) else { return }
                count += 1
                let file = "slide-film-\(name)-\(Int(after * 1000))-" + String(format: "%04d.png", ms)
                try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent(file))
            }
            #expect(count > 20)
        }
    }
}
