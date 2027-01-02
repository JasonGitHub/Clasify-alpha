import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// MENU from Songs: the main menu's cover slides in. The grey note square must not show there, as the
/// person has covers. In a real window, with the phone's `PocketScreen` and the real reducer.
/// `allLoaded`: every cover is in memory, so a square can only be the view's own.
/// `asTheApp`: a cover is in memory only from `load` seconds after the state first needs it
/// (`AppState.coversInUse`, as the phone's loader) and for `keep` seconds after it no longer does.
@MainActor @Suite(.serialized, .windowTurn) struct MenuSquareTests {
    typealias Move = ReduceMotionOffMoveTests
    enum Covers: String { case allLoaded, asTheApp, noCovers }

    /// The covers in memory. The model's time is slower than the real one, as the push is.
    @MainActor final class Memory {
        let covers: Covers, image: CGImage
        private var since: [String: Double] = [:], left: [String: Double] = [:]
        private(set) var there: Set<String> = []
        init(_ covers: Covers, image: CGImage) { self.covers = covers; self.image = image }
        /// True when a cover came or went. `slow`: how much slower the test's time is.
        func beat(_ s: AppState, slow: Double) -> Bool {
            let now = CACurrentMediaTime(), used = s.coversInUse(large: true, now: now)
            for id in used { left[id] = nil; since[id] = since[id] ?? now }
            for id in Array(since.keys) where !used.contains(id) {
                left[id] = left[id] ?? now
                if now - (left[id] ?? now) > 0.5 * slow { since[id] = nil; left[id] = nil }
            }
            let next = Set(since.filter { now - $0.value >= 0.06 * slow }.keys)
            defer { there = next }
            return next != there
        }
        /// The film's test covers: a plain color for each album, with its number.
        private var drawn: [String: CGImage] = [:]
        func numbered(_ id: String) -> CGImage {
            if let image = drawn[id] { return image }
            let number = Int(id.filter(\.isNumber)) ?? 0, hue = CGFloat((number * 61) % 100) / 100
            let picture = NSImage(size: NSSize(width: 320, height: 320), flipped: false) { rect in
                NSColor(hue: hue, saturation: 0.75, brightness: 0.8, alpha: 1).setFill()
                rect.fill()
                let text = NSAttributedString(string: "\(number)", attributes: [.font: NSFont.boldSystemFont(ofSize: 110), .foregroundColor: NSColor.white])
                let size = text.size()
                text.draw(at: NSPoint(x: (rect.width - size.width) / 2, y: (rect.height - size.height) / 2))
                return true
            }
            let made = picture.cgImage(forProposedRect: nil, context: nil, hints: nil) ?? image
            drawn[id] = made
            return made
        }
        func has(_ id: String) -> Bool { covers == .allLoaded || (covers == .asTheApp && there.contains(id)) }
    }

    final class Model: ObservableObject {
        @Published var state: AppState
        @Published var arrived = 0
        init(_ state: AppState) { self.state = state }
    }

    struct Scene: View {
        @ObservedObject var model: Model
        let driver: MoveDriver
        let memory: Memory
        var film = false
        var body: some View {
            // `arrived` is in the closure, so a cover that comes gives a new `Artwork`, as the app's redraw.
            let arrived = model.arrived
            PocketScreen(state: model.state, bezel: false)
                .environment(\.pocketMeasures, Move.measures)  // the phone's, with a slow push
                .environment(\.moveDriver, driver)
                .environment(\.artwork, Artwork { id in arrived >= 0 && memory.has(id) ? (film ? memory.numbered(id) : memory.image) : nil })
                .environment(\.reduceMotionOverride, false)
                .frame(width: Pocket.screenWidth, height: Move.size.height, alignment: .topLeading)
                .clipped()
        }
    }

    static func library() -> AppState {
        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true; s.service = .appleMusic; s.words = .appleMusic
        let songs = (0..<1_000).map { i in
            Track(id: "applemusic:song:\(i)", title: "Song \(i)", artist: "Artist \(i)", duration: 200, coverID: "small\(i)",
                  album: Album(id: "applemusic:album:l.\(i)", name: "Album \(i)", artist: "Artist \(i)"), largeCoverID: "large\(i)")
        }
        s.library = [Playlist(id: Playlist.likedSongsID, name: "Songs", tracks: songs), Playlist(id: Playlist.libraryID, name: "Library", tracks: songs)]
        s.loadedTracks = [Playlist.likedSongsID, Playlist.libraryID]
        s.stack = [Frame(screen: .main)]
        s.top.sel = s.rows(for: s.top).firstIndex { $0 == .songs } ?? 0
        s.refreshArt()
        return s
    }

    /// The picture's row at 70 % of the height: how many points of it are the cover (green), the dark
    /// ground of the panel, and the square (its longest run of the square's own blue-grey).
    static func read(_ image: CGImage) -> (cover: Int, dark: Int, square: Int) {
        let p = SlideColors(image), scale = Double(p.width) / Move.size.width, y = p.height * 7 / 10
        var cover = 0, dark = 0, run = 0, square = 0
        for x in 0..<p.width {
            let c = p[x, y]
            if c.g > 150, c.g - max(c.r, c.b) > 90 { cover += 1 }
            if max(c.r, c.g, c.b) < 60 { dark += 1 }
            // 0xd5dee8 to 0xa9b8c8: blue over green over red by about 8 to 16 each.
            let grey = (165...215).contains(c.r) && (6...20).contains(c.g - c.r) && (6...20).contains(c.b - c.g)
            run = grey ? run + 1 : 0
            square = max(square, run)
        }
        return (Int(Double(cover) / scale), Int(Double(dark) / scale), Int(Double(square) / scale))
    }

    struct SlideColors {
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
    }

    static func save(_ image: CGImage, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("menu-square-\(name).png"))
    }

    /// Rests on the menu, opens Songs, rests, presses MENU. The reads from before MENU (`rest`: the
    /// menu before Songs) and after it.
    static func run(_ covers: Covers, film: String? = nil) async throws -> (rest: (cover: Int, dark: Int, square: Int), back: [(ms: Int, cover: Int, dark: Int, square: Int)]) {
        let slow = Move.slowPush / PushTiming.phone.time
        let green = try #require(PocketSnapshotTests.solidImage(red: 0, green: 0.8, blue: 0.2))
        let memory = Memory(covers, image: green), model = Model(library()), driver = MoveDriver()
        var seed = 0
        func press(_ action: Action) {
            let at = CACurrentMediaTime(), n0 = seed
            var s = model.state
            _ = reduce(&s, action, Dependencies(now: { at }, random: { n in (n0 &* 7_919_317 &+ 104_729) % n }))
            seed += 1
            if film == "today" { s.menuArt = [] }  // as main: no cover waits, and the menu picks at the open
            model.state = s
        }
        let window = TestWindow.open(size: Move.size, Scene(model: model, driver: driver, memory: memory, film: film != nil))
        defer { window.orderOut(nil); window.close() }
        func beat() async throws {
            if memory.beat(model.state, slow: slow) { model.arrived += 1 }
            driver.tick(at: CACurrentMediaTime())
            try await BrightnessFadeTests.wait(1.0 / 120)
        }
        func rest(_ time: Double) async throws {
            let end = CACurrentMediaTime() + time
            while CACurrentMediaTime() < end { try await beat() }
        }
        try await rest(2.5)  // the panel's own 1 s fade to the first covers ends too
        let first = try #require(CoverEdgeTests.windowImage(window))
        save(first, "\(film.map { "film-" + $0 } ?? covers.rawValue)-rest")
        press(.select)
        #expect(model.state.top.screen != .main)
        try await rest(Move.settle + 0.5 * slow + 0.5)
        press(.menu)
        #expect(model.state.top.screen == .main)
        let begun = CACurrentMediaTime()
        var images: [(Int, CGImage)] = []
        while CACurrentMediaTime() - begun < Move.slowPush + 2 {
            try await beat()
            if let image = CoverEdgeTests.windowImage(window) { images.append((Int((CACurrentMediaTime() - begun) * 1000), image)) }
        }
        let back = images.map { ms, image in let r = read(image); return (ms: ms, cover: r.cover, dark: r.dark, square: r.square) }
        print("menu square \(covers.rawValue): at rest \(read(first)); after MENU, push \(Int(Move.slowPush * 1000)) ms, ms:cover/dark/square "
              + back.map { "\($0.ms):\($0.cover)/\($0.dark)/\($0.square)" }.joined(separator: " "))
        if let film {
            for (ms, image) in images { save(image, "film-\(film)" + String(format: "-%04d", ms)) }
            return (read(first), back)
        }
        for (i, r) in back.enumerated() where i % 3 == 0 || r.square > 8 { save(images[i].1, covers.rawValue + String(format: "-%04d", r.ms)) }
        return (read(first), back)
    }

    /// Control: with no cover the square shows, so the reading finds it.
    @Test func withNoCoversTheSquareShows() async throws {
        let r = try await Self.run(.noCovers)
        #expect(r.rest.square > 100 && r.rest.cover == 0)
        #expect(r.back.contains { $0.square > 100 })
    }

    /// Every cover is in memory: a square would be the view's own.
    @Test func withAllCoversLoadedNoSquareShows() async throws {
        let r = try await Self.run(.allLoaded)
        #expect(r.rest.cover > 100 && r.rest.square < 8)
        #expect(r.back.count > 5 && r.back.contains { $0.cover > 100 })
        #expect(r.back.allSatisfy { $0.square < 8 }, "the square shows with every cover loaded")
    }

    /// The covers as the phone's loader has them.
    @Test func withTheCoversTheAppHoldsNoSquareShows() async throws {
        let r = try await Self.run(.asTheApp)
        #expect(r.rest.cover > 100 && r.rest.square < 8)
        #expect(r.back.count > 5)
        let widest = r.back.map(\.square).max() ?? 0
        #expect(widest < 8, "MENU from Songs shows the note square, \(widest) points wide")
    }

    /// The film for Jason's pick (CLA-440): each frame after MENU, with numbered test covers, as on
    /// main ("today") and as on this branch ("trial").
    @Test(arguments: ["today", "trial"]) func theFilm(way: String) async throws {
        let r = try await Self.run(.asTheApp, film: way)
        let widest = r.back.map(\.square).max() ?? 0
        #expect(way == "today" ? widest > 60 : widest < 8, "\(way): the square is \(widest) points wide")
    }
}
