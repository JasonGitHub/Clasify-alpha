import AppKit
@testable import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-425 (film of the Simulator, 12-29): after MENU the main menu's cover was gone in one frame, the
/// dark ground stood there, and the next cover faded in from dark. These tests let covers land late and
/// sets change on the real `PocketScreen` in a window, with motion on, and read the cover's place as
/// often as the window gives it. Every drawn cover has full green, so any green that is missing is
/// the ground (or the square) that shows through.
@MainActor @Suite(.serialized, .windowTurn) struct CoverGroundTests {
    final class Model: ObservableObject {
        @Published var state: AppState
        @Published var landed: Set<String>
        init(_ state: AppState, landed: Set<String>) { self.state = state; self.landed = landed }
    }

    struct Scene: View {
        @ObservedObject var model: Model
        let images: [String: CGImage]
        var body: some View {
            let landed = model.landed, images = images
            PocketScreen(state: model.state, bezel: false)
                .environment(\.pocketMeasures, .phone)
                .environment(\.reduceMotionOverride, false)  // the CI Mac has Reduce Motion on
                .environment(\.artwork, Artwork({ landed.contains(String($0.prefix(2))) ? images[String($0.prefix(1))] : nil }))
                .frame(width: CoverGroundTests.size.width, height: CoverGroundTests.size.height, alignment: .topLeading)
                .clipped()
        }
    }

    static let size = CGSize(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight)

    /// Eight covers of set `name`: "a" yellow, "b" cyan, "c" white.
    static func set(_ name: String) -> [ClasifyCore.Track] {
        (0..<8).map { i in
            ClasifyCore.Track(id: "\(name)\(i)", title: "Song \(i)", artist: "Artist", duration: 200, coverID: "\(name)\(i)s",
                              largeCoverID: "\(name)\(i)L")
        }
    }
    static func all(_ name: String) -> Set<String> { Set((0..<8).map { "\(name)\($0)" }) }

    static func images() throws -> [String: CGImage] {
        ["a": try #require(PocketSnapshotTests.solidImage(red: 1, green: 1, blue: 0)),
         "b": try #require(PocketSnapshotTests.solidImage(red: 0, green: 1, blue: 1)),
         "c": try #require(PocketSnapshotTests.solidImage(red: 1, green: 1, blue: 1))]
    }

    static func menu(_ tracks: [ClasifyCore.Track]) -> AppState {
        var s = PocketSnapshotTests().phoneLibrary()
        s.setupDone = true
        s.current = nil; s.isPlaying = false
        s.stack = [Frame(screen: .main)]
        s.mainArt = tracks
        return s
    }

    struct Step { let at: Double, change: @MainActor () -> Void }
    struct Read { let at: Double, red: Int, green: Int }

    /// The cover low in the half screen, under the gloss.
    static func read(_ window: NSWindow, at: Double) throws -> Read {
        let image = try #require(CoverEdgeTests.windowImage(window), "no window picture")
        let p = try #require(K3DRimTests.rgba(image, image.width, image.height))
        let i = (image.height * 4 / 5 * image.width + image.width * 3 / 4) * 4
        return Read(at: at, red: Int(p[i]), green: Int(p[i + 1]))
    }

    /// Each step's change at its time, and the reads from the first change until `end` seconds.
    static func reads(_ window: NSWindow, _ steps: [Step], end: Double) async throws -> [Read] {
        let start = CACurrentMediaTime()
        var left = steps[...], out: [Read] = []
        while true {
            let now = CACurrentMediaTime() - start
            while let next = left.first, next.at <= now { left.removeFirst(); next.change() }
            try await BrightnessFadeTests.wait(1.0 / 120)
            out.append(try read(window, at: CACurrentMediaTime() - start))
            if now > end { return out }
        }
    }

    static func line(_ reads: [Read]) -> String {
        reads.map { String(format: "%.2f:%d/%d", $0.at, $0.red, $0.green) }.joined(separator: " ")
    }

    enum Case: String, CaseIterable, Sendable {
        /// A set shows its one loaded cover in cover 0's place; then cover 0 lands.
        case itsOwnCoverLands
        /// The same, but the covers land one after the other, each 0.05 s.
        case coversLandOneByOne
        /// Another set, all loaded.
        case anotherSet
        /// Another set with one cover loaded; the others land inside the fade.
        case anotherSetWhoseCoversLandInTheFade
        /// Two other sets, the second inside the first one's fade.
        case twoSets
        /// Cover 0 lands, and another set comes inside its fade.
        case itsOwnCoverLandsThenAnotherSet
    }

    /// A set with covers 0 to 6 cyan ("b") and cover 7, which stands in for them, yellow ("a").
    static let mixed = Array(set("b").prefix(7) + set("a").suffix(1))

    static func run(_ what: Case) async throws -> [Read] {
        let images = try images(), late = mixed
        let model: Model, steps: [Step]
        switch what {
        case .itsOwnCoverLands:
            let m = Model(menu(late), landed: ["a7"])
            (model, steps) = (m, [Step(at: 0) { m.landed.formUnion(all("b")) }])
        case .coversLandOneByOne:
            let m = Model(menu(late), landed: ["a7"])
            (model, steps) = (m, [5, 2, 6, 0, 1, 3, 4].enumerated().map { n, i in Step(at: Double(n) * 0.05) { m.landed.insert("b\(i)") } })
        case .anotherSet:
            let m = Model(menu(set("a")), landed: all("a").union(all("b")))
            (model, steps) = (m, [Step(at: 0) { m.state.mainArt = set("b") }])
        case .anotherSetWhoseCoversLandInTheFade:
            let m = Model(menu(set("c")), landed: all("c").union(["a7"]))
            (model, steps) = (m, [Step(at: 0) { m.state.mainArt = late }, Step(at: 0.3) { m.landed.formUnion(all("b")) }])
        case .twoSets:
            let m = Model(menu(set("a")), landed: all("a").union(all("b")).union(all("c")))
            (model, steps) = (m, [Step(at: 0) { m.state.mainArt = set("b") }, Step(at: 0.3) { m.state.mainArt = set("c") }])
        case .itsOwnCoverLandsThenAnotherSet:
            let m = Model(menu(late), landed: all("c").union(["a7"]))
            (model, steps) = (m, [Step(at: 0) { m.landed.formUnion(all("b")) }, Step(at: 0.3) { m.state.mainArt = set("c") }])
        }
        let window = TestWindow.open(size: size, Scene(model: model, images: images))
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(1)
        let first = try read(window, at: 0)
        try #require(first.green > 240 && first.red > 240, "the cover before: \(first)")
        let out = try await reads(window, steps, end: 1.8)
        print("CLA-425 \(what.rawValue): system Reduce Motion \(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion), the views got false; s:red/green "
            + line(out))
        return out
    }

    /// No read shows the ground between two covers.
    @Test(arguments: Case.allCases) func theGroundNeverShowsBetweenTwoCovers(what: Case) async throws {
        let reads = try await Self.run(what)
        let least = try #require(reads.map(\.green).min())
        #expect(least > 235, "\(what.rawValue): the ground shows, green \(least) of 255: \(Self.line(reads))")
    }

    /// One cover gives way to the next over at least two reads.
    @Test(arguments: [Case.itsOwnCoverLands, .anotherSet]) func aCoverGoesOverMoreThanOneFrame(what: Case) async throws {
        var mids = 0, most = 0
        for _ in 0..<3 where mids < 2 {
            let reads = try await Self.run(what)
            mids = reads.filter { $0.red > 25 && $0.red < 230 }.count
            most = max(most, reads.filter { $0.at < 0.6 }.count)
            #expect(try #require(reads.last).red < 25, "\(what.rawValue): the next cover did not come")
        }
        #expect(mids >= 2, "\(what.rawValue): \(mids) reads part way, of \(most) in the fade")
    }

    /// The control: a cover at 80 % over the ground is seen.
    @Test func theReadsSeeTheGround() async throws {
        let window = TestWindow.open(size: Self.size, ZStack { Pocket.ink; Color(red: 0, green: 1, blue: 1).opacity(0.8) })
        defer { window.orderOut(nil); window.close() }
        try await BrightnessFadeTests.wait(0.3)
        #expect(try Self.read(window, at: 0).green < 225)
    }

    // MARK: - The cause (prints only)

    final class Place: ObservableObject { @Published var source = 0 }

    /// `MainArt`'s way to change a layer's cover, on plain colors, with one part changed at a time.
    struct Swap: View {
        @ObservedObject var place: Place
        let timeline: Bool, hold: Double, image: CGImage?
        var body: some View {
            ZStack {
                Pocket.ink
                if timeline { TimelineView(.animation(minimumInterval: 1.0 / 30)) { _ in cover } } else { cover }
            }
        }
        private var cover: some View {
            let source = place.source
            return ZStack {
                Group {
                    if let image {
                        PanningCover(image: image, side: 250, pan: nil, elapsed: 0)
                    } else {
                        Color(red: source % 2 == 0 ? 1 : 0, green: 1, blue: 1)
                    }
                }
                .id(source)
                .zIndex(Double(source))
                .transition(.asymmetric(insertion: .opacity, removal: .opacity.animation(.linear(duration: hold).delay(MainArt.fade))))
            }
            .animation(.linear(duration: MainArt.fade), value: source)
        }
    }

    @Test func whichPartDropsTheOldCover() async throws {
        let white = try #require(PocketSnapshotTests.solidImage(red: 1, green: 1, blue: 1))
        for (timeline, hold, image) in [(false, 0.0, nil), (true, 0, nil), (false, 0.01, nil), (true, 0.01, nil),
                                        (false, 0, white), (true, 0, white), (true, 0.01, white)] as [(Bool, Double, CGImage?)] {
            for changes in [1, 3] {
                let place = Place()
                let window = TestWindow.open(size: Self.size, Swap(place: place, timeline: timeline, hold: hold, image: image))
                defer { window.orderOut(nil); window.close() }
                try await BrightnessFadeTests.wait(0.5)
                let reads = try await Self.reads(window, (0..<changes).map { n in Step(at: Double(n) * 0.1) { place.source += 1 } }, end: 1.1)
                print("CLA-425 part: timeline \(timeline), removal \(hold) s, \(image == nil ? "color" : "layer cover"), changes \(changes): least green "
                    + "\(reads.map(\.green).min() ?? -1); " + Self.line(reads))
            }
        }
    }
}
