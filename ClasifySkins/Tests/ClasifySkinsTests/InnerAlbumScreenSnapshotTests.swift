import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Skins 1 (#1170): the Duo inner display's album screen, held wide: the strip, the title and the
/// background, at one place of the strip. 3x pictures for the MATCH go to `SNAPSHOT_DIR` as
/// `duo-inner-<what>.png`: the middle album, half way through a swipe, the first and the last
/// album, and an iPhone 17 Pro Max on its side.
@Suite @MainActor struct InnerAlbumScreenSnapshotTests {
    static let duo = CGSize(width: 951, height: 669), side = CGSize(width: 956, height: 440)
    static let scale = 3

    /// Apple Music on the phone with `count` albums, one song each, cover "c<i>" (flat colors).
    static func albums(_ count: Int = 9) -> AppState {
        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.stack = [Frame(screen: .main)]
        let tracks = (0..<count).map { i in
            Track(id: "t\(i)", title: "t\(i)", artist: "a", duration: 100, coverID: "c\(i)",
                  album: Album(id: "applemusic:album:\(i)", name: "Album \(i)", artist: "Artist \(i)"))
        }
        s.library = [Playlist(id: Playlist.libraryID, name: "Library", tracks: tracks)]
        s.loadedTracks = [Playlist.libraryID]
        return s
    }

    static let art = Artwork { PocketSnapshotTests.flatCover($0) }

    /// The screen at `place`, read back; also saved as `duo-inner-<what>.png`.
    func render(_ s: AppState, place: Double, size: CGSize = duo, backdrops: [String: CGImage] = [:],
                art: Artwork = InnerAlbumScreenSnapshotTests.art, fade: InnerFadeMode = .asOne, fold: Double = 0,
                openFade: InnerOpenFade = .asOne, time: Double? = nil, reduceMotion: Bool? = nil,
                loadAge: Double? = nil, _ what: String) throws -> NSBitmapImageRep {
        let view = InnerAlbumFrame(state: s, place: place, size: size, given: backdrops, fadeMode: fade, fold: fold,
                                   openFade: openFade, scrolls: false)
            .environment(\.artwork, art)
            .environment(\.animationTime, time)  // #1252: the roll's clock (nil: at its start)
            .environment(\.reduceMotionOverride, reduceMotion)
            .environment(\.loadEndAge, loadAge)  // #1259: one known frame of the rows' arrival
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(Self.scale)
        let image = try #require(renderer.cgImage, "\(what): no picture")
        #expect(image.width == Int(size.width) * Self.scale && image.height == Int(size.height) * Self.scale, "\(what)")
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("duo-inner-\(what).png"))
        }
        return bitmap
    }

    /// The color at design point (x, y), 0...255.
    func rgb(_ b: NSBitmapImageRep, _ x: Double, _ y: Double) -> (r: Int, g: Int, b: Int) {
        let c = b.colorAt(x: Int(x * Double(Self.scale)), y: Int(y * Double(Self.scale)))?.usingColorSpace(.sRGB) ?? .clear
        return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }

    /// CLA-402: the saved sRGB bytes at design point (x, y) of a `scale` x picture, as the PNG holds
    /// them. `rgb` converts through `NSColor`, which reads dark grays about 10 higher (122 as 140).
    func raw(_ b: NSBitmapImageRep, _ x: Double, _ y: Double, scale: Int = InnerAlbumScreenSnapshotTests.scale) -> (r: Int, g: Int, b: Int) {
        var p = [Int](repeating: 0, count: max(b.samplesPerPixel, 4))
        b.getPixel(&p, atX: Int(x * Double(scale)), y: Int(y * Double(scale)))
        return (p[0], p[1], p[2])
    }

    /// The brightest gray in a band of rows across the title's place (the cover's width).
    func brightest(_ b: NSBitmapImageRep, top: Double, height: Double, center: Double = 475.5) -> Int {
        var most = 0
        for y in stride(from: top, to: top + height, by: 1) {
            for x in stride(from: center - 170, to: center + 170, by: 1) {
                let c = rgb(b, x, y)
                most = max(most, min(c.r, c.g, c.b))
            }
        }
        return most
    }

    func flat(_ id: String) throws -> (r: Int, g: Int, b: Int) {
        let image = try #require(PocketSnapshotTests.flatCover(id))
        let c = NSBitmapImageRep(cgImage: image).colorAt(x: 32, y: 32)?.usingColorSpace(.sRGB) ?? .clear
        return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }

    func near(_ a: (r: Int, g: Int, b: Int), _ b: (r: Int, g: Int, b: Int), _ by: Int = 10) -> Bool {
        abs(a.r - b.r) <= by && abs(a.g - b.g) <= by && abs(a.b - b.b) <= by
    }





    /// A many-coloured cover, drawn here (never a real album cover): four color blocks with a
    /// light band, so the cover-coloured background can be judged.
    static func colorfulCover() -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: 256, height: 256, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let blocks: [(CGRect, (CGFloat, CGFloat, CGFloat))] = [
            (CGRect(x: 0, y: 128, width: 128, height: 128), (0.93, 0.27, 0.21)),
            (CGRect(x: 128, y: 128, width: 128, height: 128), (0.98, 0.76, 0.18)),
            (CGRect(x: 0, y: 0, width: 128, height: 128), (0.16, 0.45, 0.86)),
            (CGRect(x: 128, y: 0, width: 128, height: 128), (0.18, 0.68, 0.42)),
        ]
        for (r, (red, green, blue)) in blocks {
            c.setFillColor(CGColor(srgbRed: red, green: green, blue: blue, alpha: 1))
            c.fill(r)
        }
        c.setFillColor(CGColor(srgbRed: 0.95, green: 0.93, blue: 0.88, alpha: 1))
        c.fill(CGRect(x: 0, y: 112, width: 256, height: 32))
        return c.makeImage()
    }


    /// Every cover casts the mock's shadow (22 down, 50 soft, black 42 %), the turned ones too:
    /// under the cover the background is darker than with no cover at all.

    /// Finds where the shadow is lost (CI on 9e66712: the middle cover has its shadow, the first
    /// side cover has none). One shape with a shadow, under three projections; the darkest gray in a
    /// band under the shape. `padded`: the same turn with room for the shadow inside the view.

    /// Designer 2 (MATCH on 7811148): on a phone on its side the finished strip fades as one
    /// picture, by screen place. Where two faded covers overlap, the pixel is the nearer cover
    /// (as drawn with no fade) blended with the background only: no cover shows through another.
    /// `eachLayer`, the way of 7811148, must fail the same check, so the test can see the fault.

    /// A phone on its side half way through a swipe, for the MATCH.

    /// 17 albums at place 8: all 8 side covers on each side, so the picture shows the fade at
    /// both ends (9 albums give only 4 each side, all inside the fade's full part).




}
