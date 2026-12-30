import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// A press while a slide still runs starts a second slide. The screens of both slides must lie side by
/// side as in one slide: one place on the glass shows one list, never two over each other.
/// First on the numbers (`ClockedSide.place`), then in a real window with the phone's `PocketScreen`.
@MainActor @Suite struct SlideCutPlaceTests {
    static let length = PushTiming.phone.time

    /// The largest part of the width that two screens share, over the time of `presses` (seconds):
    /// screen 0 rests, and each press pushes the next one in, the same way.
    static func shared(_ presses: [Double], forward: Bool) -> Double {
        let d = MoveDriver(), curve = PocketScreen.curve(.phone)
        var begun = 0, most = 0.0, t = 0.0
        while t < (presses.last ?? 0) + length {
            if begun < presses.count, t >= presses[begun] {
                begun += 1
                d.begin(seq: begun, length: length, curve: curve, at: t, forward: forward)
            }
            d.tick(at: t)
            // A screen that leaves is there until the slide that took it away is over.
            // One whose place a newer screen has is not drawn.
            let there = (0...begun).filter { $0 == begun || (t < presses[$0] + length && !d.clock.replaced($0, .push)) }
            let places = there.map { MoveOverlapTests.drawn(d.clock, screen: $0, leaves: $0 < begun, forward: forward) }.sorted()
            for (a, b) in zip(places, places.dropFirst()) { most = max(most, 1 - (b - a)) }
            t += 1.0 / 240
        }
        return most
    }

    @Test(arguments: [true, false]) func oneSlideSharesNoPlace(forward: Bool) {
        #expect(Self.shared([0], forward: forward) < 0.001)
    }

    @Test(arguments: [0.08, 0.15, 0.25], [true, false]) func aSecondSlideSharesNoPlace(after: Double, forward: Bool) {
        let shared = Self.shared([0, after], forward: forward)
        print("slide cut place: second \(forward ? "push" : "pop") after \(after) s: two screens share \(Int(shared * 100)) % of the width")
        #expect(shared < 0.02)
    }

    /// Before SwiftUI begins its animation of a screen that leaves (`moving` 0), its slide can already
    /// run on the clock. Then it moves with the slide, beside the new screen. At rest it stays at home.
    @Test(arguments: [ClockedKind.push, .screen]) func aLeavingScreenMovesFromItsFirstFrame(kind: ClockedKind) {
        let d = MoveDriver()
        func place(_ seq: Int, entering: Bool, moving: Double) -> Double {
            ClockedSide.place(clock: d.clock, moving: moving, entering: entering, seq: seq, came: seq,
                              from: entering ? 1 : 0, to: entering ? 0 : -1, forward: true, kind: kind).side
        }
        d.begin(seq: 1, length: 1, curve: nil, at: 0, whole: kind == .screen)
        #expect(place(1, entering: false, moving: 0) == 0)  // the screen that comes in stays when it is home
        d.tick(at: 0.25)
        #expect(place(0, entering: false, moving: 0) == -0.25)
        #expect(place(1, entering: true, moving: 1) == 0.75)
        d.tick(at: 1)
        #expect(place(0, entering: false, moving: 0) == 0)  // its slide is over: as before
        #expect(place(1, entering: false, moving: 0) == 0)
    }
}

/// The same in a window. Each list carries a half clear red band on its top edge, as wide as the
/// list box. Where two lists lie over each other the band is darker, and that width is the fault.
@MainActor @Suite(.serialized, .windowTurn) struct SlideCutWindowTests {
    typealias Move = ReduceMotionOffMoveTests
    static let band = Double(Pocket.paneWidth)

    struct Scene: View {
        @ObservedObject var model: Move.Model
        let driver: MoveDriver
        let art: Artwork
        var body: some View {
            PocketScreen(state: model.state, bezel: false)
                .environment(\.pocketMeasures, Move.measures)  // the phone's, with a slow push
                .environment(\.moveDriver, driver)
                .environment(\.artwork, art)
                .environment(\.moveMarker, {
                    AnyView(Color(red: 1, green: 0, blue: 0).opacity(0.5).frame(width: SlideCutWindowTests.band, height: 4)
                        .frame(width: 1, height: 1, alignment: .topLeading))
                })
                .environment(\.reduceMotionOverride, false)
                .frame(width: Pocket.screenWidth, height: Move.size.height, alignment: .topLeading)
                .clipped()
        }
    }

    enum Case: String, CaseIterable {
        case oneSlide, listThenMenu, listInList, backTwice, songsThenMenu

        /// The screens at rest, then after each press.
        var stacks: [[Screen]] {
            let songs = Screen.tracks(playlist: Playlist.likedSongsID)
            return switch self {
            case .oneSlide: [[.main], [.main, .playlists]]
            case .listThenMenu: [[.main], [.main, .playlists], [.main]]
            case .listInList: [[.main], [.main, .artists], [.main, .artists, .albums]]
            case .backTwice: [[.main, .artists, .albums], [.main, .artists], [.main]]
            case .songsThenMenu: [[.main], [.main, songs], [.main]]
            }
        }
    }

    /// The third row is picked, so no picked row lies under the band.
    static func pick(_ s: AppState) -> AppState {
        var s = s
        for i in s.stack.indices { s.stack[i].sel = 2 }
        return s
    }

    /// The row of the picture through the lists' bands at rest, and the green of one band there.
    static func line(_ image: CGImage) -> (row: Int, green: Double)? {
        let p = Pixels(image), scale = Double(p.width) / Move.size.width
        let rows = (0..<p.height).filter { y in
            (0..<Int(band * scale) - 2).allSatisfy { p.red($0, y) && p[$0, y].g > 90 }
        }
        guard let last = rows.last else { return nil }
        var first = last
        for y in rows.reversed().dropFirst() where y == first - 1 { first = y }
        let row = (first + last) / 2
        return (row, Double(p[Int(band * scale / 2), row].g))
    }

    struct Pixels {
        let width: Int, height: Int, bytes: [UInt8]
        init(_ image: CGImage) {
            width = image.width; height = image.height
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            let ctx = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            ctx?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            self.bytes = bytes
        }
        subscript(x: Int, y: Int) -> (r: Int, g: Int, b: Int) {
            let i = (y * width + x) * 4
            return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
        }
        func red(_ x: Int, _ y: Int) -> Bool { let c = self[x, y]; return c.r > 200 && c.r - max(c.g, c.b) > 70 }
    }

    struct Read { let time: Double, one: Double, two: Double, image: CGImage }

    /// Presses `after` seconds apart (as in a push of the phone's 0.28 s; the push here is slower by `slow`).
    static func run(_ what: Case, after: Double) async throws -> [Read] {
        let slow = Move.slowPush / PushTiming.phone.time
        let white = try #require(PocketSnapshotTests.solidImage(red: 1, green: 1, blue: 1))
        var state = PocketSnapshotTests().swipeLibrary().0
        state.setupDone = true
        state.stack = what.stacks[0].map { Frame(screen: $0) }
        let model = Move.Model(state: pick(state), reduceMotion: false), driver = MoveDriver()
        let window = TestWindow.open(size: Move.size, Scene(model: model, driver: driver, art: Artwork { _ in white }))
        defer { window.orderOut(nil); window.close() }
        func beat() async throws {
            driver.tick(at: CACurrentMediaTime())
            try await BrightnessFadeTests.wait(1.0 / 120)
        }
        for _ in 0..<60 { try await beat() }
        let rest = try #require(CoverEdgeTests.windowImage(window))
        let atRest = try #require(line(rest), "\(what): no band at rest")
        let begun = CACurrentMediaTime()
        var presses: [Double] = [], images: [(Double, CGImage)] = []
        while CACurrentMediaTime() - begun < Double(what.stacks.count - 2) * after * slow + Move.slowPush + 0.3 {
            let now = CACurrentMediaTime() - begun
            if presses.count < what.stacks.count - 1, now >= Double(presses.count) * after * slow {
                model.state = pick(Move.go(model.state, to: what.stacks[presses.count + 1]))
                presses.append(now)
            }
            try await beat()
            if let image = CoverEdgeTests.windowImage(window) { images.append((CACurrentMediaTime() - begun, image)) }
        }
        let reads = images.map { time, image in
            let p = Pixels(image), scale = Double(p.width) / Move.size.width
            let greens = (0..<p.width).filter { p.red($0, atRest.row) }.map { Double(p[$0, atRest.row].g) }
            let two = greens.filter { $0 < atRest.green * 0.75 }.count
            return Read(time: time, one: Double(greens.count - two) / scale, two: Double(two) / scale, image: image)
        }
        let name = "\(what.rawValue)-\(Int(after * 1000))"
        print("slide cut \(name): presses at \(presses.map { Int($0 * 1000) }) ms of a push of \(Int(Move.slowPush * 1000)) ms, one band green \(Int(atRest.green)); "
              + "ms:points with one list/with two " + reads.map { "\(Int($0.time * 1000)):\(Int($0.one))/\(Int($0.two))" }.joined(separator: " "))
        if let worst = reads.max(by: { $0.two < $1.two }) { save(worst.image, "\(name)-worst") }
        return reads
    }

    static func save(_ image: CGImage, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("slide-cut-\(name).png"))
    }

    /// Control: one slide, so the reading finds no fault where there is none.
    @Test func oneSlideShowsOneListAtAPlace() async throws {
        let reads = try await Self.run(.oneSlide, after: 0)
        #expect(reads.count > 5 && reads.contains { $0.one > 20 })
        #expect(reads.allSatisfy { $0.two < 4 })
    }

    @Test(arguments: [Case.listThenMenu, .listInList, .backTwice, .songsThenMenu], [0.08, 0.15, 0.25])
    func aPressDuringASlideShowsOneListAtAPlace(what: Case, after: Double) async throws {
        let reads = try await Self.run(what, after: after)
        #expect(reads.count > 5)
        let most = reads.map(\.two).max() ?? 0
        #expect(most < 4, "\(what) \(after) s: two lists lie over each other on \(Int(most)) points")
        // The lists lie side by side, so one band goes over the whole list box: a hole is a gap between them.
        let least = reads.map { $0.one + $0.two }.min() ?? 0
        #expect(least > Self.band - 4, "\(what) \(after) s: a gap of \(Int(Self.band - least)) points between two lists")
    }
}
