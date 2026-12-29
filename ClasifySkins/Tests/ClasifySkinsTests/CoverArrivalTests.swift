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

    /// The phone's measures with a phone's pixels: over 300 pixels a cover asks for its large picture
    /// (`CoverSize.ids`), whatever the Mac's display (Codex on #1544).
    static var measures: PocketMeasures {
        var m = PocketMeasures.phone
        // 3 pixels a point in all: 432 for a Cover Flow cover, so the small picture may stand in too.
        m.pointsPerUnit = 3 / max(NSScreen.main?.backingScaleFactor ?? 1, 1)
        return m
    }
    /// The large picture was asked for and given.
    static var largeGiven = 0
    static func give(_ image: CGImage) -> CGImage { largeGiven += 1; return image }

    final class Model: ObservableObject {
        @Published var state: AppState
        @Published var there = false
        /// The large picture came too (the default one stands in before it).
        @Published var large = false
        init(_ state: AppState) { self.state = state }
    }

    struct Scene: View {
        @ObservedObject var model: Model
        let driver: MoveDriver
        let image: CGImage
        var largeImage: CGImage?
        var body: some View {
            let there = model.there, large = model.large
            PocketScreen(state: model.state, bezel: false)
                .environment(\.pocketMeasures, CoverArrivalTests.measures)
                .environment(\.moveDriver, driver)
                .environment(\.artwork, Artwork { id in
                    guard let largeImage, id.hasPrefix("large") else { return there ? image : nil }
                    return large ? CoverArrivalTests.give(largeImage) : nil
                })
                .environment(\.reduceMotionOverride, false)
                .frame(width: Pocket.screenWidth, height: MenuSquareTests.Move.size.height, alignment: .topLeading)
                .clipped()
        }
    }

    /// The window, and its pictures from an arrival on.
    @MainActor final class Rig {
        let model: Model, driver = MoveDriver(), window: NSWindow
        init(_ state: AppState, twoPictures: Bool = false) throws {
            let green = try #require(PocketSnapshotTests.solidImage(red: 0, green: 0.8, blue: 0.2))
            let second = try #require(PocketSnapshotTests.solidImage(red: 0, green: 0.8, blue: 0.2))
            model = Model(state)
            window = TestWindow.open(size: MenuSquareTests.Move.size, Scene(
                model: model, driver: driver, image: green,
                largeImage: twoPictures ? second : nil))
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

    /// How far the place is from the ground, by channel.
    static func contrast(_ image: CGImage) -> [Double] {
        let p = Colors(image), m = PocketMeasures.phone, scale = Double(p.width) / MenuSquareTests.Move.size.width
        let y = Int((19 + m.nowCoverTop + m.nowCoverSide * 0.8) * scale)
        let place = p[Int((m.nowCoverLeft + 14) * scale), y], ground = p[Int((Pocket.screenWidth - 14) * scale), y]
        return [Double(place.r - ground.r), Double(place.g - ground.g), Double(place.b - ground.b)]
    }

    /// The part of the place that the square and the cover fill together, in percent (0: the bare ground).
    /// The green cover has far more contrast than the square, so `covered` reads 100 for a cover at a
    /// quarter of its strength with no square under it; here each has its own share.
    static func shares(_ image: CGImage, square q: [Double], cover c: [Double]) -> (square: Double, cover: Double) {
        let v = contrast(image)
        func dot(_ a: [Double], _ b: [Double]) -> Double { zip(a, b).reduce(0) { $0 + $1.0 * $1.1 } }
        let qq = dot(q, q), cc = dot(c, c), qc = dot(q, c), vq = dot(v, q), vc = dot(v, c), d = max(qq * cc - qc * qc, 1)
        return ((vq * cc - vc * qc) / d * 100, (vc * qq - vq * qc) / d * 100)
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

    /// As the film: the empty Now Playing (Shuffle Songs waits for its list) gets its song, and the
    /// cover comes `delay` seconds later, some of them while the empty form still fades out.
    /// Returns the covered part by time after the song, in percent of the square before it
    /// (no cover), or as the shares of the square and the cover together.
    static func songComes(coverAfter delay: Double?) async throws -> [(ms: Int, part: Double, image: CGImage)] {
        var s = MenuSquareTests.library()
        s.stack = [Frame(screen: .main), Frame(screen: .nowLoading(list: Playlist.likedSongsID), loading: true)]
        let rig = try Rig(s)
        defer { rig.close() }
        try await rig.rest(0.8)
        let first = try #require(CoverEdgeTests.windowImage(rig.window)), square = covered(first)
        try #require(square > 15, "the square is not there: \(square)")
        let begun = CACurrentMediaTime()
        s.top.screen = .now
        s.top.loading = false
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "applemusic:song:7")
        rig.model.state = s
        var reads: [(ms: Int, part: Double, image: CGImage)] = []
        while CACurrentMediaTime() - begun < (delay ?? 0.4) + 0.6 {
            if let delay, !rig.model.there, CACurrentMediaTime() - begun >= delay { rig.model.there = true }
            try await rig.beat()
            if let image = CoverEdgeTests.windowImage(rig.window) {
                reads.append((Int((CACurrentMediaTime() - begun) * 1000), covered(image) / square * 100, image))
            }
        }
        guard delay != nil, let end = reads.last else { return reads }
        let q = contrast(first), c = contrast(end.image)
        return reads.map {
            let part = shares($0.image, square: q, cover: c)
            return (ms: $0.ms, part: part.square + part.cover, image: $0.image)
        }
    }

    @Test func nowPlayingsPlaceIsNeverEmptyAsItsSongComes() async throws {
        var empty: [String] = [], least = 100.0
        for delay in [0, 0.05, 0.1, 0.15, 0.2, 0.25, 0.3, 0.35, 0.45] {
            for n in 0..<3 {
                let reads = try await Self.songComes(coverAfter: delay)
                let ms = Int(delay * 1000)
                print("cover arrival song, cover after \(ms) ms, try \(n): " + reads.map { "\($0.ms):\(Int($0.part))" }.joined(separator: " "))
                #expect(reads.last.map { Self.contrast($0.image)[0] < -150 } ?? false, "the green cover came")
                guard let at = reads.indices.min(by: { reads[$0].part < reads[$1].part }) else { continue }
                least = min(least, reads[at].part)
                if reads[at].part < 50 {
                    empty.append("\(ms) ms")
                    if empty.count <= 3 {
                        for i in max(0, at - 1)...min(reads.count - 1, at + 1) { Self.save(reads[i].image, "song-\(ms)-\(n)-\(String(format: "%04d", reads[i].ms))") }
                    }
                }
            }
        }
        print("cover arrival song: empty in \(empty.count) of 27 tries, least \(Int(least)) %, cover after \(empty)")
        #expect(empty.isEmpty, "the cover's place is empty in \(empty.count) of 27 tries: cover after \(empty)")
    }

    /// Control: a song whose cover does not come keeps the square, so the reading above is not the sweep's.
    @Test func withNoCoverTheSquareStaysAsTheSongComes() async throws {
        for _ in 0..<3 {
            let reads = try await Self.songComes(coverAfter: nil)
            #expect(reads.count > 3)
            #expect(reads.allSatisfy { $0.part > 50 }, "least \(Int(reads.map(\.part).min() ?? 0)) %")
        }
    }

    /// As the film: Dark Mode, the covers come while the strip moves; the default picture comes first and
    /// the large one just after it (`gap` seconds), as two loads do. Control, `gap` -1: every cover is there
    /// from the start, so the reading does not take the moving strip itself for a cover that goes.
    @Test(arguments: [-1, 0, 0.03, 0.08]) func aCoverInAMovingDarkCoverFlowNeverGoesBack(gap: Double) async throws {
        var s = MenuSquareTests.library()
        s.darkMode = .on
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
        s.top.sel = 100
        let rig = try Rig(s, twoPictures: true)
        defer { rig.close() }
        var back = 0, worst = 0.0
        Self.largeGiven = 0
        for n in 0..<Self.tries {
            rig.model.there = gap < 0
            rig.model.large = gap < 0
            rig.model.state.top.sel = 100 + n * 20
            try await rig.rest(1.2)
            let begun = CACurrentMediaTime()
            var step = 0, reads: [(ms: Int, green: Double, image: CGImage)] = []
            while CACurrentMediaTime() - begun < 1.2 {
                let time = CACurrentMediaTime() - begun
                // Four steps of the wheel, 80 ms apart; the covers come after the second.
                if step < 4, time >= Double(step) * 0.08 { step += 1; rig.model.state.top.sel += 1 }
                if !rig.model.there, time >= 0.12 { rig.model.there = true }
                if !rig.model.large, time >= 0.12 + gap { rig.model.large = true }
                try await rig.beat()
                if let image = CoverEdgeTests.windowImage(rig.window) { reads.append((Int((CACurrentMediaTime() - begun) * 1000), Self.green(image), image)) }
            }
            let full = try #require(reads.last).green
            try #require(full > 40, "the covers came: \(full)")
            if n < 4 { print("cover arrival moving, gap \(gap), try \(n): " + reads.map { "\($0.ms):\(Int($0.green / full * 100))" }.joined(separator: " ")) }
            var top = 0.0, fall = 0.0, at = 0
            for (i, r) in reads.enumerated() {
                top = max(top, r.green)
                if (top - r.green) / full * 100 > fall { fall = (top - r.green) / full * 100; at = i }
            }
            worst = max(worst, fall)
            if fall > 25 {
                back += 1
                if back <= 2 {
                    for i in max(0, at - 1)...min(reads.count - 1, at + 1) { Self.save(reads[i].image, "moving-\(Int(gap * 1000))-\(n)-\(String(format: "%04d", reads[i].ms))") }
                }
            }
        }
        #expect(Self.largeGiven > 0, "the large picture is never asked for")
        print("cover arrival moving, gap \(gap): back in \(back) of \(Self.tries) tries, worst fall \(Int(worst)) %")
        #expect(back == 0, "covers go back to the square in \(back) of \(Self.tries) tries, worst fall \(Int(worst)) %")
    }
}
