import AppKit
import ClasifyCore
import SwiftUI
import Testing
@testable import ClasifySkins

/// iPhone first run "Fade in" (mock 26 `ym()`, `pen()`), covers flow (mock chip 10 `flow()`,
/// `halo()`): after Allow a pen of light writes "Music", the person's covers flow along the silk
/// behind it, the screen turns light, then all fades in order and the main menu fades in. Times in seconds since Allow (`FirstRunFlow.startAt`).
@Suite struct FirstMusicTests {
    func close(_ a: Double, _ b: Double, _ within: Double = 1e-6) -> Bool { abs(a - b) <= within }


    /// Covers flow (mock chip 10 `flow()`, glossy cards chip 11): 70 + 30 z units a second right
    /// to left, fading in over 0.5 s from 0.5 s (or from their birth), gone past x -60.

    /// Glossy cards (chip 11 `flow()`): size (26 + 14 z) x (.82 + .3 (1 - x/600)), alpha
    /// (.9 + .1 z) x fade-in x soft screen edges (80 units), yaw = clamp(angle x 2.4 +
    /// .28 sin(.9 t + 1.7 k), +-1), sheen at (x - 330 + 60 z) / 170.

    /// The shadow is made once per slot (no blur per frame): the blurred square fills the middle
    /// and fades out to nothing inside the sprite's edge.



    /// A press while Hello's camera still moves (the tip shows at 3.0 s, the camera rests later):
    /// the first Music frame has the word at the scale and place of the last Hello frame.



    /// Issue #1161: `over` pauses the timeline at doneAt + 0.05 s, and a paused timeline keeps its
    /// last frame date. When no frame came in [doneAt, doneAt + 0.05) (frame steps over 50 ms), that
    /// date is before doneAt: the scene (the word, the light screen's tint) stayed under every
    /// screen. Once `over`, the flow draws nothing, whatever the date.


    /// A flowing cover rides the silk's slowed wave clock through the hold and the exit
    /// (Designer 2, 12-19), so it stays on its line; before the slowdown both clocks are one.

}

/// The MATCH pictures (Designer 2, then the CTO): the Pro Max at 1x and 3x at the spec's times,
/// and with `SNAPSHOT_DIR` a 60 fps film of phases 4 to 6 (the screen only, 1x).
@Suite @MainActor struct FirstMusicSnapshotTests {
    static let proMax = CGSize(width: 440, height: 956)
    static let safe = EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)
    static let ids = (0..<12).map { "cover-\($0)" }

    /// Twelve plain covers in the hello colors, as the loader would give them.
    static let covers: [String: CGImage] = {
        let colors: [UInt32] = [0x8e5cc6, 0x2d8be0, 0x3fb6c9, 0x5cc24a, 0xf2c230, 0xf28a30, 0xe65c9c, 0x1b1f24, 0xd6e2ec, 0x7a4a2a, 0x2a6a4a, 0xc0c0c0]
        var out: [String: CGImage] = [:]
        for (i, id) in ids.enumerated() {
            let c = CGContext(data: nil, width: 60, height: 60, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            let v = colors[i]
            c.setFillColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
            c.fill(CGRect(x: 0, y: 0, width: 60, height: 60))
            c.setFillColor(gray: 1, alpha: 0.35)
            c.fill(CGRect(x: 0, y: 30, width: 30, height: 30))
            out[id] = c.makeImage()!
        }
        return out
    }()

    /// First run v2 MATCH: libraries of 15, 60, 185 and 400 albums, each album its own color
    /// (golden-angle hues) with a light corner, so a repeat would show as two same squares.
    static let library: [String: CGImage] = {
        var out: [String: CGImage] = [:]
        for i in 0..<400 {
            let c = CGContext(data: nil, width: 60, height: 60, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            let color = NSColor(hue: (Double(i) * 0.381966).truncatingRemainder(dividingBy: 1), saturation: 0.55 + 0.4 * Double(i % 3) / 2,
                                brightness: 0.45 + 0.45 * Double(i % 4) / 3, alpha: 1)
            c.setFillColor(color.cgColor)
            c.fill(CGRect(x: 0, y: 0, width: 60, height: 60))
            c.setFillColor(gray: 1, alpha: 0.35)
            c.fill(CGRect(x: 0, y: 30, width: 30, height: 30))
            out["album-\(i)"] = c.makeImage()!
        }
        return out
    }()

    static let artwork = Artwork { covers[$0] ?? library[$0] }

    /// Glossy cards MATCH (CTO: flat squares hide the sheen and the far-side shade): album covers
    /// with detail, drawn here (the repo is public, so no real album art): a two-color gradient, a
    /// big disc, thin stripes and a dark title bar, different for each album.
    static let textured: [String: CGImage] = {
        var out: [String: CGImage] = [:]
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        for i in 0..<400 {
            let side = 120
            let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            let hue = (Double(i) * 0.381966).truncatingRemainder(dividingBy: 1)
            let a = NSColor(hue: hue, saturation: 0.75, brightness: 0.35 + 0.15 * Double(i % 3), alpha: 1).cgColor
            let b = NSColor(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1), saturation: 0.55, brightness: 0.95, alpha: 1).cgColor
            let gradient = CGGradient(colorsSpace: space, colors: [a, b] as CFArray, locations: [0, 1])!
            c.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: Double(side), y: Double(side)), options: [])
            c.setFillColor(NSColor(hue: (hue + 0.5).truncatingRemainder(dividingBy: 1), saturation: 0.6, brightness: 0.9, alpha: 0.85).cgColor)
            let r = 22.0 + Double(i % 5) * 6
            c.fillEllipse(in: CGRect(x: 30 + Double(i % 7) * 6 - r / 2, y: 40 + Double(i % 4) * 8 - r / 2, width: r, height: r))
            c.setFillColor(gray: 1, alpha: 0.18)
            for k in 0..<6 { c.fill(CGRect(x: 0, y: 8 + Double(k) * (6 + Double(i % 3)), width: Double(side), height: 1.5)) }
            c.setFillColor(gray: 0.05, alpha: 0.8)
            c.fill(CGRect(x: 10, y: 96, width: 60 + Double(i % 4) * 10, height: 10))
            out["album-\(i)"] = c.makeImage()!
        }
        return out
    }()

    static let texturedArtwork = Artwork { textured[$0] }

    /// Hello (the device arrived at 100), the press at 101, Allow at 103, the covers at 103.5,
    /// the library at 104: the normal path. Covers flow: with `ready`, the playlists, the All list
    /// and the main menu covers end then too, so "You’re all set" comes at 107.95 (ready by 4.95 s)
    /// and the exit at 109.45; with none, the cap: 115 and 116.5.
    func allowed(albums: Int? = nil, ready: Double? = nil) -> AppState {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        let env = { (now: Double) in Dependencies(now: { now }, random: { _ in 0 }) }
        _ = reduce(&s, .libraryWords(.appleMusic), env(99))
        _ = reduce(&s, .launch, env(100))
        _ = reduce(&s, .restored(token: 1, ok: false), env(100))
        _ = reduce(&s, .select, env(101))
        _ = reduce(&s, .authDone(token: s.top.token, ok: true), env(103))
        let ids = albums.map { n in (0..<n).map { "album-\($0)" } } ?? Self.ids
        _ = reduce(&s, .firstRunCovers(ids.map { FirstRunAlbum(cover: $0) }), env(103.5))
        let songs = ids.enumerated().map { Track(id: "t\($0.offset)", title: "Song \($0.offset)", artist: "Artist", duration: 200, coverID: $0.element) }
        _ = reduce(&s, .tracksLoaded(token: s.top.token, playlist: s.albumsList, tracks: songs), env(104))
        if let ready {
            let list = Playlist(id: "focus", name: "Focus", tracks: [], trackCount: 8, coverID: ids.first)
            _ = reduce(&s, .playlistsRefreshed([list]), env(ready))
            _ = reduce(&s, .artTracksRead(token: s.artReads[Playlist.allSongsID] ?? -1, playlist: Playlist.allSongsID, tracks: songs), env(ready))
            _ = reduce(&s, .firstRunMenuCoversLoaded, env(ready))
        }
        return s
    }

    func exited(_ s: AppState) -> AppState {
        var s = s
        let at = s.firstRun.exitAt ?? 0
        _ = reduce(&s, .tick, Dependencies(now: { at }, random: { _ in 0 }))
        return s
    }

    func render(_ state: AppState, at time: Double, scale: Int, _ name: String?, screenOnly: Bool = false,
                artwork: Artwork = Self.artwork) throws -> NSBitmapImageRep {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, Self.safe)
            .environment(\.animationTime, time)
            .environment(\.artwork, artwork)
            .frame(width: Self.proMax.width, height: Self.proMax.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = CGFloat(scale)
        var image = try #require(renderer.cgImage)
        #expect(image.width == Int(Self.proMax.width) * scale)
        if screenOnly {
            let look = PhoneLook(size: Self.proMax, safe: Self.safe, screenHeight: PocketMeasures.phone.screenHeight)
            let r = look.screen.applying(CGAffineTransform(scaleX: CGFloat(scale), y: CGFloat(scale))).integral
            image = try #require(image.cropping(to: r))
        }
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let name, let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            let url = URL(fileURLWithPath: dir).appendingPathComponent(name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try png.write(to: url)
        }
        return bitmap
    }

    func rgb(_ b: NSBitmapImageRep, _ x: CGFloat, _ y: CGFloat, _ scale: Int) -> (r: Int, g: Int, b: Int) {
        let c = b.colorAt(x: Int(x) * scale, y: Int(y) * scale)?.usingColorSpace(.sRGB) ?? .clear
        return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }

    /// Points in `rect` (points) whose sRGB red + green + blue is above `sum`, read from the
    /// picture's bytes in sRGB (no per-point color conversion).
    func lighterPoints(_ b: NSBitmapImageRep, than sum: Int, in rect: CGRect, _ scale: Int) throws -> Int {
        let image = try #require(b.cgImage)
        let (w, h) = (image.width, image.height)
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let c = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        #expect(drawn)
        let r = rect.applying(CGAffineTransform(scaleX: CGFloat(scale), y: CGFloat(scale))).integral
            .intersection(CGRect(x: 0, y: 0, width: w, height: h))
        var count = 0
        for y in Int(r.minY)..<Int(r.maxY) {  // rows from the top: the context keeps the image's order in memory
            for x in Int(r.minX)..<Int(r.maxX) {
                let i = (y * w + x) * 4
                if Int(bytes[i]) + Int(bytes[i + 1]) + Int(bytes[i + 2]) > sum { count += 1 }
            }
        }
        return count
    }


    /// Covers flow MATCH: the flow at 2 s, 3.5 s, the end of the writing and 7 s for the four
    /// library sizes, 1x and 3x. The covers loop through the albums: a small library comes round
    /// again, never the same album next to itself on a wave.

    /// The word stays at full strength until 0.2 s after the fade starts (no dim after "You’re all
    /// set"), then fades out in one fall. Read at the middle of the pen line, with no covers (none
    /// in memory), as its distance from the screen under it (the same point once all is gone).
    /// Ready at 10 s: the screen is fully light by then (6.4 s), so only the word changes.

    /// The MATCH films (screen only, 1x), glossy cards with detailed covers (`textured`): ready at
    /// 3 s and 10 s with 400 and 15 albums, and never (the 12 s cap) with 400. 20 frames a second
    /// while the cards cross the middle (2.5 to 4 s: the sheen), around "You’re all set" (±0.5 s)
    /// and from the fade's start to its end + 0.05 s, 4 a second elsewhere; 3x stills at 3 s and
    /// the end of the writing. Only with `SNAPSHOT_DIR` (CI), to keep the plain test run short.
}

/// Set 139 fault 1: the flow asks for its covers until they have faded out (the exit + 0.6 s), then
/// for none: each lookup of a cover the cache dropped started a load (~1700 a second in 139).
