import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-308 (Jason 01:29 JST 12-18, "yeah take it out"): a fast spin on the phone shows the real
/// neighbours of the middle album, also while the big letter shows; there is no second strip
/// with one cover per letter, so the side covers do not change when the letter goes.
///
/// - The glide's closed form (`CoverFlowSpring`, also the thumb's follow) is SwiftUI's own spring.
/// - A 60 fps film of one spin (`phone-pro-max-cla308-spin-film-<n>.png` at 1x, every frame, and
///   `cla308-spin-film.txt`): a cover in the middle of every frame, the middle albums in order.
/// - When the letter goes, only the letter box changes on screen (the covers stay).
/// - The MATCH pictures: Pro Max + SE, White + Blue, 1x + 2x
///   (`phone-<phone>-cla308-spin-<state>-<glass>.png`, `...-1x.png`).
@MainActor
@Suite struct CoverFlowSpinSnapshotTests {
    let snapshots = PocketSnapshotTests()

    // MARK: The glide's curve

    /// The closed form against SwiftUI's `Spring(response: 0.3, dampingRatio: 1)` (the built
    /// glide, `CoverFlowStrip.glide`), from rest and with a speed, within 0.01 place over 1 s.
    @Test func theClosedFormIsSwiftUIsSpring() {
        let spring = Spring(response: CoverFlowSpring.response, dampingRatio: 1)
        for (from, to, speed) in [(0.0, 5.0, 0.0), (3.0, 4.0, 12.0), (10.0, 2.0, -30.0), (0.4, 0.0, 5.0)] {
            let ours = CoverFlowSpring(at: from, speed: speed, target: to, now: 0)
            var worst = 0.0
            for i in 0...100 {
                let t = Double(i) * 0.01
                let theirs = spring.value(fromValue: from, toValue: to, initialVelocity: speed, time: t)
                worst = max(worst, abs(theirs - ours.pos(at: t)))
            }
            print(String(format: "CLA-308: spring %.1f -> %.1f at %.1f places/s: largest gap %.5f place", from, to, speed, worst))
            #expect(worst < 0.01)
        }
    }

    // MARK: The library

    /// 60 albums, 12 letters (A to L) of 5 each. Album i has the plain color `flowColors[i % 12]`.
    /// Album 17 has no cover (the notes square).
    func letterLibrary() -> (AppState, Artwork) {
        var s = snapshots.phoneLibrary()
        let tracks = (0..<60).map { i in
            let letter = String(UnicodeScalar(UInt8(65 + i / 5)))
            return Track(id: "f\(i)", title: "Song \(i)", artist: "Artist \(letter)", duration: 200,
                         coverID: i == 17 ? nil : "f\(i)",
                         album: Album(id: "applemusic:album:f\(i)", name: "\(letter) Album \(i % 5)", artist: "Artist \(letter)"))
        }
        s.library[0].tracks = tracks
        if let i = s.library.firstIndex(where: { $0.id == Playlist.libraryID }) { s.library[i].tracks = tracks }
        s.current = nil; s.isPlaying = false
        s.coverFlowShows = .albumsOnly
        s.refreshArt()
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
        s.top.sel = 2  // "A Album 2": inside the letter A, not its first
        let images = PocketSnapshotTests.flowColors.map { PocketSnapshotTests.solidImage(red: $0.0, green: $0.1, blue: $0.2) }
        let art = Artwork { id in
            guard id.hasPrefix("f"), let i = Int(id.dropFirst()) else { return nil }
            return images[i % images.count]
        }
        return (s, art)
    }

    /// One pixel of a picture, at pixel (not point) `x`, `y`, as 0-255 sRGB.
    static func pixel(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int) {
        guard x >= 0, y >= 0, x < bitmap.pixelsWide, y < bitmap.pixelsHigh,
              let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return (-1, -1, -1) }
        return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }

    func reduceAt(_ s: inout AppState, _ action: Action, _ now: Double) {
        _ = reduce(&s, action, Dependencies(now: { now }, random: { _ in 0 }))
    }

    /// The phone screen with the strip drawn at `realPos` (where the built glide is: a finger's
    /// place stands for it, so the picture shows that moment of the glide).
    func screen(_ state: AppState, realPos: Double, phone: PocketSnapshotTests.Phone, art: Artwork) -> some View {
        var s = state
        s.flowGesture = .drag(start: realPos, travel: 0)
        return PocketSkin(state: s, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, art)
            .environment(\.animationTime, 1)
            .frame(width: phone.size.width, height: phone.size.height)
    }

    func picture(_ view: some View, scale: CGFloat) throws -> CGImage {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        return try #require(renderer.cgImage)
    }

    func save(_ image: CGImage, _ name: String) throws {
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
        }
    }

    // MARK: One spin, frame by frame

    /// One frame of the spin: the store and the built glide's place.
    struct SpinFrame {
        let t: Double
        let state: AppState
        let realPos: Double
    }

    /// Cover Flow on `start`, then `steps` fast steps forward and `back` steps back (0.05 s apart)
    /// from t = 1, the letter's time-out and the glide to rest, at 60 fps until `end`. At `moved`
    /// the thumb moves by 4 degrees, which keeps the letter for 0.5 s more (#1491).
    func spin(steps: Int, back: Int = 0, moved: Double? = nil, end: Double, start: Int = 2,
              each: (SpinFrame) throws -> Void = { _ in }) rethrows -> [SpinFrame] {
        var (s, _) = letterLibrary()
        s.top.sel = start
        var real = CoverFlowSpring(at: Double(start), now: 0)
        var actions: [(Double, Int)] = (0..<steps).map { (1 + Double($0) * 0.05, 1) }
        actions += (0..<back).map { (1 + Double(steps + $0) * 0.05, -1) }
        var frames: [SpinFrame] = []
        for n in 0...Int(end * 60) {
            let t = Double(n) / 60
            while let next = actions.first, next.0 <= t {
                actions.removeFirst()
                reduceAt(&s, .wheel(next.1), next.0)
                real.retarget(Double(s.top.sel), now: next.0)
            }
            if let moved, n == Int(moved * 60) { reduceAt(&s, .wheelThumb(.moved), t) }
            reduceAt(&s, .tick, t)
            let frame = SpinFrame(t: t, state: s, realPos: real.rests(at: t) ? real.target : real.pos(at: t))
            frames.append(frame)
            try each(frame)
        }
        return frames
    }

    /// The film: every frame of a 20-step spin (the phone's letter shows from the 15th step one
    /// way, CLA-369) at 60 fps at 1x on the Pro Max, with its list. Each frame has a cover in the
    /// middle (never the empty ground), the middle albums come in their order, and the spin stops
    /// on the store's album.
    @Test func aSpinsFramesAlwaysShowACoverInTheMiddleInOrder() throws {
        let (_, art) = letterLibrary()
        let phone = try #require(PocketSnapshotTests.phones.first { $0.name == "pro-max" })
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let m = PocketMeasures.phone
        let x = Int(look.screen.minX + Pocket.screenWidth / 2 * look.scale)
        let y = Int(look.screen.minY + (19 + m.flowTop + m.flowSide * 0.3) * look.scale)
        var lines = ["frame t(s) sel letter real-pos middle-album seen-color"]
        var seen: [Int] = []
        var lettered = 0, n = 0
        let frames = try spin(steps: 20, end: 3.8) { frame in
            defer { n += 1 }
            let image = try picture(screen(frame.state, realPos: frame.realPos, phone: phone, art: art), scale: 1)
            try save(image, "phone-pro-max-cla308-spin-film-\(String(format: "%03d", n))")
            let c = Self.pixel(NSBitmapImageRep(cgImage: image), x, y)  // 1x: points are pixels
            let colors = PocketSnapshotTests.flowColors
            let near = colors.indices.min { a, b in
                PocketSnapshotTests.distance(c, colors[a]) < PocketSnapshotTests.distance(c, colors[b])
            }!
            let middle = Int(frame.realPos.rounded())
            if frame.state.coverFlowLetter != nil { lettered += 1 }
            // A cover, or the notes square of the album with no cover: never the screen's ground.
            #expect(PocketSnapshotTests.distance(c, colors[near]) < 60 || middle == 17, "frame \(n): no cover in the middle \(c)")
            lines.append(String(format: "%d %.3f %d %@ %.3f %d %d", n, frame.t, frame.state.top.sel,
                                frame.state.coverFlowLetter ?? "-", frame.realPos, middle, near))
            seen.append(middle)
        }
        #expect(lettered > 30, "letter frames \(lettered)")
        #expect(zip(seen, seen.dropFirst()).allSatisfy { $0 <= $1 }, "middle albums go back: \(seen)")
        #expect(seen.last == frames.last?.state.top.sel)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            try lines.joined(separator: "\n").write(toFile: dir + "/cla308-spin-film.txt", atomically: true, encoding: .utf8)
        }
    }

    // MARK: The letter goes, the covers stay

    /// Jason (build 122): "after i stop, the side covers will change?". At the stop, the screen
    /// with the letter up and the screen once it has gone differ only inside the letter box: no
    /// cover, side or middle, changes.
    @Test func whenTheLetterGoesTheCoversStay() throws {
        let (_, art) = letterLibrary()
        let frames = spin(steps: 20, moved: 2.4, end: 3.8, each: { _ in })
        let up = try #require(frames.last { $0.state.coverFlowLetter != nil })
        let gone = try #require(frames.last)
        #expect(gone.state.coverFlowLetter == nil && gone.state.top.sel == up.state.top.sel)
        #expect(up.realPos == Double(up.state.top.sel), "at rest while the letter is up")
        for phone in PocketSnapshotTests.phones where phone.name != "16" {
            let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
            let before = NSBitmapImageRep(cgImage: try picture(screen(up.state, realPos: up.realPos, phone: phone, art: art), scale: 2))
            let after = NSBitmapImageRep(cgImage: try picture(screen(gone.state, realPos: gone.realPos, phone: phone, art: art), scale: 2))
            // The letter box: its changed pixels, which must lie in one block in the screen's middle.
            var changed: [(Int, Int)] = []
            for py in 0..<before.pixelsHigh {
                for px in 0..<before.pixelsWide where Self.pixel(before, px, py) != Self.pixel(after, px, py) {
                    changed.append((px, py))
                }
            }
            let m = PocketMeasures.phone
            let midX = Double((look.screen.minX + Pocket.screenWidth / 2 * look.scale) * 2)
            let midY = Double((look.screen.minY + (19 + m.flowTop + m.flowSide / 2) * look.scale) * 2)
            let half = Double(62 * look.scale * 2) / 2 + 2  // the letter box is 62 points square
            let outside = changed.filter { abs(Double($0.0) - midX) > half || abs(Double($0.1) - midY) > half }
            print("CLA-308 \(phone.name): the letter's end changes \(changed.count) pixels, \(outside.count) outside the letter box")
            #expect(!changed.isEmpty, "\(phone.name): the letter box should go")
            #expect(outside.isEmpty, "\(phone.name): pixels change outside the letter box: \(outside.prefix(5))")
        }
    }

    // MARK: The MATCH pictures

    /// A spin's states, on the Pro Max and the SE, White and Dark, 1x and 2x: at rest, the letter
    /// coming, mid-spin (two frames), the stop with the letter up, the letter gone.
    @Test func theSpinsStates() throws {
        let (_, art) = letterLibrary()
        let lastStep = 1 + 19 * 0.05
        for phone in PocketSnapshotTests.phones where phone.name != "16" {
            for glass in [ScreenGlass.white, .dark] {
                var taken: Set<String> = [], came: Double?
                func once(_ name: String, _ frame: SpinFrame, when: Bool) throws {
                    guard when, taken.insert(name).inserted else { return }
                    var s = frame.state
                    s.phoneLook = glass
                    let view = screen(s, realPos: frame.realPos, phone: phone, art: art)
                    let file = "phone-\(phone.name)-cla308-spin-\(name)-\(glass.rawValue.lowercased())"
                    try save(try picture(view, scale: 2), file)
                    try save(try picture(view, scale: 1), file + "-1x")
                }
                _ = try spin(steps: 20, end: 3.8) { f in
                    if f.state.coverFlowLetter != nil && came == nil { came = f.t }
                    try once("rest", f, when: f.t >= 0.5)
                    try once("letter-comes", f, when: came.map { f.t >= $0 + 0.07 } ?? false)
                    try once("mid-spin-a", f, when: f.t >= lastStep - 0.2)
                    try once("mid-spin-b", f, when: taken.contains("mid-spin-a") && f.t >= lastStep - 0.2 + 1.0 / 60)
                    try once("stop-letter-up", f, when: f.t >= lastStep + 0.4)
                    try once("letter-gone", f, when: f.t >= 3.4)
                }
                #expect(taken.count == 6, "\(phone.name): states drawn \(taken.sorted())")
            }
        }
    }
}
