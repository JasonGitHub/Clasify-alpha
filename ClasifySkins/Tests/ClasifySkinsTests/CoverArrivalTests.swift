import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// A cover comes to a place that shows the grey note square. In a real window, with the phone's
/// `PocketScreen`; made-up songs, one green cover. What a film of the app showed (fault hunt, film 3):
/// Now Playing's place was empty between the square and the cover, and covers in Cover Flow showed at
/// full for a moment, went back to the square and then faded in.
@MainActor @Suite(.serialized, .windowTurn) struct CoverArrivalTests {
    typealias Colors = MenuSquareTests.SlideColors

    final class Model: ObservableObject {
        @Published var state: AppState
        @Published var there = false
        init(_ state: AppState) { self.state = state }
    }

    struct Scene: View {
        @ObservedObject var model: Model
        let driver: MoveDriver
        let image: CGImage
        var body: some View {
            let there = model.there
            PocketScreen(state: model.state, bezel: false)
                .environment(\.pocketMeasures, .phone)
                .environment(\.moveDriver, driver)
                .environment(\.artwork, Artwork { _ in there ? image : nil })
                .environment(\.reduceMotionOverride, false)
                .frame(width: Pocket.screenWidth, height: MenuSquareTests.Move.size.height, alignment: .topLeading)
                .clipped()
        }
    }

    /// The window, and its pictures from an arrival on.
    @MainActor final class Rig {
        let model: Model, driver = MoveDriver(), window: NSWindow
        init(_ state: AppState) throws {
            let green = try #require(PocketSnapshotTests.solidImage(red: 0, green: 0.8, blue: 0.2))
            model = Model(state)
            window = TestWindow.open(size: MenuSquareTests.Move.size, Scene(model: model, driver: driver, image: green))
        }
        func close() { window.orderOut(nil); window.close() }
        func beat() async throws {
            driver.tick(at: CACurrentMediaTime())
            try await BrightnessFadeTests.wait(1.0 / 120)
        }
        func rest(_ time: Double) async throws {
            let end = CACurrentMediaTime() + time
            while CACurrentMediaTime() < end { try await beat() }
        }
        /// The covers come. `busy`: the main thread is held twice and the state changes, as when a
        /// read of the library lands with them.
        func arrival(busy: Bool) async throws -> [(ms: Int, image: CGImage)] {
            var images: [(ms: Int, image: CGImage)] = []
            let begun = CACurrentMediaTime()
            func shoot() {
                if let image = CoverEdgeTests.windowImage(window) { images.append((Int((CACurrentMediaTime() - begun) * 1000), image)) }
            }
            model.there = true
            if busy {
                try await beat(); shoot()
                usleep(60_000)
                model.state.library[1].trackCount += 1
                try await beat(); shoot()
                usleep(60_000)
            }
            while CACurrentMediaTime() - begun < 0.7 { try await beat(); shoot() }
            return images
        }
    }

    static func save(_ image: CGImage, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("cover-arrival-\(name).png"))
    }

    static let tries = 12

    /// Now Playing. How much of the cover's place is covered, in percent of the square's own contrast
    /// to the ground beside it (19: the title bar): 100 or more is the square or the cover, 0 the bare ground.
    static func covered(_ image: CGImage) -> Double {
        let p = Colors(image), m = PocketMeasures.phone, scale = Double(p.width) / MenuSquareTests.Move.size.width
        let y = Int((19 + m.nowCoverTop + m.nowCoverSide * 0.8) * scale)
        let place = p[Int((m.nowCoverLeft + 14) * scale), y], ground = p[Int((Pocket.screenWidth - 14) * scale), y]
        return Double(max(abs(place.r - ground.r), abs(place.g - ground.g), abs(place.b - ground.b)))
    }

    @Test(arguments: [false, true]) func nowPlayingsPlaceIsNeverEmptyWhenTheCoverComes(busy: Bool) async throws {
        var s = MenuSquareTests.library()
        s.stack = [Frame(screen: .main), Frame(screen: .now)]
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "applemusic:song:0")
        let rig = try Rig(s)
        defer { rig.close() }
        var least = 100.0, empty = 0
        for n in 0..<Self.tries {
            rig.model.there = false
            rig.model.state.current = TrackRef(playlist: Playlist.likedSongsID, track: "applemusic:song:\(n)")
            try await rig.rest(0.8)
            let before = try #require(CoverEdgeTests.windowImage(rig.window)), square = Self.covered(before)
            try #require(square > 15, "the square is not there: \(square)")
            let reads = try await rig.arrival(busy: busy)
            let parts = reads.map { (ms: $0.ms, part: Self.covered($0.image) / square * 100, image: $0.image) }
            let low = try #require(parts.min { $0.part < $1.part })
            if n < 3 { print("cover arrival now, busy \(busy), try \(n): " + parts.map { "\($0.ms):\(Int($0.part))" }.joined(separator: " ")) }
            if low.part < 50 {
                empty += 1
                if empty <= 2 {
                    Self.save(before, "now-\(busy ? "busy" : "quiet")-\(n)-before"); Self.save(low.image, "now-\(busy ? "busy" : "quiet")-\(n)-\(low.ms)")
                }
            }
            least = min(least, low.part)
            #expect((parts.last?.part ?? 0) > 100, "the cover came")
        }
        print("cover arrival now, busy \(busy): empty in \(empty) of \(Self.tries) tries, least \(Int(least)) %")
        #expect(empty == 0, "the cover's place is empty in \(empty) of \(Self.tries) tries, least \(Int(least)) % of the square")
    }

    /// Cover Flow. How green the row through the covers is: 0 with squares, 100 with every cover.
    static func green(_ image: CGImage) -> Double {
        let p = Colors(image), m = PocketMeasures.phone, scale = Double(p.width) / MenuSquareTests.Move.size.width
        let y = Int((19 + m.flowTop + m.flowSide * 0.25) * scale)
        var sum = 0
        for x in 0..<p.width { let c = p[x, y]; sum += max(0, c.g - max(c.r, c.b)) }
        return Double(sum) / Double(p.width)
    }

    @Test(arguments: [false, true]) func aCoverInCoverFlowNeverGoesBackToTheSquare(busy: Bool) async throws {
        var s = MenuSquareTests.library()
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
        s.top.sel = 100
        let rig = try Rig(s)
        defer { rig.close() }
        var back = 0, worst = 0.0
        for n in 0..<Self.tries {
            rig.model.there = false
            rig.model.state.top.sel = 100 + n * 20
            try await rig.rest(1.2)
            let before = Self.green(try #require(CoverEdgeTests.windowImage(rig.window)))
            #expect(before < 2, "squares before: \(before)")
            let reads = try await rig.arrival(busy: busy)
            let full = Self.green(try #require(reads.last).image)
            try #require(full > 40, "the covers came: \(full)")
            let parts = reads.map { (ms: $0.ms, part: Self.green($0.image) / full * 100, image: $0.image) }
            if n < 3 { print("cover arrival flow, busy \(busy), try \(n): " + parts.map { "\($0.ms):\(Int($0.part))" }.joined(separator: " ")) }
            var top = 0.0, fall = 0.0, at = 0
            for (i, r) in parts.enumerated() {
                top = max(top, r.part)
                if top - r.part > fall { fall = top - r.part; at = i }
            }
            worst = max(worst, fall)
            if fall > 15 {
                back += 1
                if back <= 2, at > 0 { Self.save(parts[at - 1].image, "flow-\(n)-\(parts[at - 1].ms)"); Self.save(parts[at].image, "flow-\(n)-\(parts[at].ms)") }
            }
        }
        print("cover arrival flow, busy \(busy): back in \(back) of \(Self.tries) tries, worst fall \(Int(worst)) %")
        #expect(back == 0, "covers go back to the square in \(back) of \(Self.tries) tries, worst fall \(Int(worst)) %")
    }
}
