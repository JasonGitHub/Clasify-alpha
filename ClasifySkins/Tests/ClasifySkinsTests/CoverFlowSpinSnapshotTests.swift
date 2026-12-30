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

    // MARK: The letter goes, the covers stay

    /// Jason (build 122): "after i stop, the side covers will change?". At the stop, the screen
    /// with the letter up and the screen once it has gone differ only inside the letter box: no
    /// cover, side or middle, changes.

    // MARK: The MATCH pictures

    /// A spin's states, on the Pro Max and the SE, White and Dark, 1x and 2x: at rest, the letter
    /// coming, mid-spin (two frames), the stop with the letter up, the letter gone.
}
