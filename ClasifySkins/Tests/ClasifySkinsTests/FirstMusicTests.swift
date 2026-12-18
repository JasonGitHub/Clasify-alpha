import AppKit
import ClasifyCore
import SwiftUI
import Testing
@testable import ClasifySkins

/// iPhone first run "Fade in", PR C (mock 26 `ym()`, `flow()`, `pen()`): after Allow a pen of
/// light writes "Music", the person's covers ride the silk onto it, the screen turns light, then
/// all fades and the main menu fades in. Times in seconds since Allow (`FirstRunFlow.startAt`).
@Suite struct FirstMusicTests {
    func close(_ a: Double, _ b: Double, _ within: Double = 1e-6) -> Bool { abs(a - b) <= within }

    @Test func theMusicPathIsTheMockStandIn() {
        // `MUS` is a stand-in until Designer 2 sends our own path: one constant to swap.
        #expect(FirstMusic.musicPath.hasPrefix("M35 128 C22 130 18 100 30 80"))
        #expect(FirstMusic.musicPath.hasSuffix("M475 101 L477 100"))
        let length = FirstMusic.shape.length
        #expect(length > 2000 && length < 2400)  // the mock's getTotalLength is ~2180
        #expect(FirstMusic.shape.mainLength < length && length - FirstMusic.shape.mainLength < 2.3)
    }

    @Test func theTilesFollowThePenInWritingOrderAndTheDotComesLast() {
        let tiles = FirstMusic.tiles
        let n = Int(FirstMusic.shape.length * 0.37 / (5.6 * 0.78))
        #expect(tiles.count == n + 1 && tiles.count > 170 && tiles.count < 200)  // ~184 + the dot
        let dot = tiles.last!
        #expect(dot.dot && dot.u == 1 && tiles.dropLast().allSatisfy { !$0.dot })
        #expect(close(dot.arrive, FirstRunFlow.read - 0.25))
        #expect(tiles.dropLast().allSatisfy { $0.arrive < dot.arrive && $0.arrive >= 1.55 })
        // The writing order: the tiles land along the pen, a little shuffled (+-0.05 s).
        for (a, b) in zip(tiles.dropLast(), tiles.dropLast().dropFirst()) { #expect(b.arrive > a.arrive - 0.1) }
        // No tile rides in after the writing.
        #expect(tiles.allSatisfy { $0.arrive <= FirstRunFlow.read })
        #expect(tiles.allSatisfy { $0.xd <= 600 && $0.xd > $0.x && (0...600).contains($0.x) })
        #expect(tiles.allSatisfy { abs($0.angle) <= .pi / 2 + 1e-9 })
        // A tile shows (and takes its cover) from the silk's start, and before it lands.
        #expect(tiles.allSatisfy { FirstMusic.shows($0) >= FirstMusic.w0 && FirstMusic.shows($0) < $0.arrive })
        #expect(FirstMusic.ambient.count == 26 && FirstMusic.ambient.allSatisfy { $0.born < FirstRunFlow.read - 1.4 + 0.5 })
    }

    @Test func thePenWritesFrom1_15sToTheEndOfTheWriting() {
        #expect(FirstMusic.written(at: 1.15) == 0 && FirstMusic.written(at: 0.5) == 0)
        #expect(FirstMusic.written(at: FirstRunFlow.read) == 1)
        #expect(FirstMusic.written(at: 3) > 0.1 && FirstMusic.written(at: 3) < 0.9)
        // The i dot shows only at the end of the writing.
        #expect(FirstMusic.dot(at: 4.5) == 0 && close(FirstMusic.dot(at: FirstRunFlow.read), 1, 1e-6))
    }

    @Test func theScreenTurnsLightAndTheTextTurnsDark() {
        #expect(FirstMusic.light(at: 1.6) == 0 && close(FirstMusic.light(at: FirstRunFlow.read + 1), 1))
        #expect(FirstMusic.blend(at: 1.6) == 0 && FirstMusic.blend(at: FirstRunFlow.read + 1) == 1)
        #expect(FirstMusic.tone(at: 2) == 0 && FirstMusic.tone(at: FirstRunFlow.read + 1) == 1)
        let half = (1...600).map { Double($0) / 100 }.first { FirstMusic.tone(at: $0) >= 0.5 }!
        #expect(half > 3 && half < 5)
    }

    @Test func theSilkSlowsToAboutHalfSpeedInTheHold() {
        let read = FirstRunFlow.read
        #expect(FirstMusic.silkClock(100, t: read) == 100)  // full speed until the writing ends
        let step = FirstMusic.silkClock(130.01, t: read + 30.01) - FirstMusic.silkClock(130, t: read + 30)
        #expect(close(step / 0.01, 0.45, 0.01))
    }

    @Test func theExitFadesTheFlowOutAndTheMenuIn() {
        let exit = 200.0
        #expect(FirstMusic.fade(at: 199, exitAt: nil) == 1 && FirstMusic.fade(at: 199, exitAt: exit) == 1)
        #expect(FirstMusic.fade(at: exit + 1, exitAt: exit) == 0 && close(FirstMusic.fade(at: exit + 0.5, exitAt: exit), 0.5))
        #expect(close(FirstMusic.menu(at: exit + 0.45, exitAt: exit), 0) && close(FirstMusic.menu(at: exit + 1.6, exitAt: exit), 1))
        #expect(close(FirstMusic.menu(at: exit + 0.45 + 0.575, exitAt: exit), 0.5))
    }

    @Test func theBottomLineSaysAllSetOnceWithAShortDip() {
        var flow = FirstRunFlow(startAt: 100)
        // Before the library: "Getting your music", in from 0.7 s over 0.45 s.
        #expect(FirstMusic.line(at: 100.5, flow) == ("Getting your music", 0))
        #expect(close(FirstMusic.line(at: 101.15, flow).opacity, 1))
        #expect(FirstMusic.line(at: 120, flow) == ("Getting your music", 1))
        // Ready in the writing: the words switch at 6.1 s, through a 0.36 s dip.
        flow.readyAt = 103
        #expect(FirstMusic.line(at: 106.0, flow).words == "Getting your music")
        #expect(FirstMusic.line(at: 106.1, flow).opacity < 0.01)
        #expect(FirstMusic.line(at: 106.2, flow).words == "You’re all set")
        #expect(close(FirstMusic.line(at: 106.3, flow).opacity, 1))
        // Ready late: no dip before it (it was not known); the words switch 0.18 s after it.
        flow.readyAt = 110
        #expect(FirstMusic.line(at: 110, flow).words == "Getting your music" && close(FirstMusic.line(at: 110, flow).opacity, 1))
        #expect(FirstMusic.line(at: 110.2, flow).words == "You’re all set")
        // A failed read: never "You’re all set"; the line fades out with the flow.
        var failed = FirstRunFlow(startAt: 100)
        failed.failedAt = 104
        #expect(FirstMusic.line(at: 105.3, failed) == ("Getting your music", 1))
        #expect(close(FirstMusic.line(at: 106.8, failed).opacity, 0))
    }

    @Test @MainActor func aTileWithNoCoverYetTakesOneThatCameAndKeepsIt() {
        let picks = FirstMusicPicks()
        #expect(picks.pick(4, wish: "w", ready: []) == nil)  // no cover at all: no tile
        #expect(picks.pick(4, wish: "w", ready: ["a", "b"]) == "a" || picks.pick(4, wish: "w", ready: ["a", "b"]) == "b")
        let first = picks.pick(4, wish: "w", ready: ["a", "b"])
        #expect(picks.pick(4, wish: "w", ready: ["a", "b", "w"]) == first)  // no swap in flight
        #expect(picks.pick(5, wish: "w", ready: ["a", "b", "w"]) == "w")  // its own when it came
    }

    @Test @MainActor func aTakenCoverStaysWhenALaterReadPushesItOutOfTheList() {
        let picks = FirstMusicPicks()
        #expect(picks.pick(0, wish: "song", ready: ["song"]) == "song")
        // The small read came later, went first and cut the list: "song" left it.
        let sources = picks.sources(["album-1", "album-2"])
        #expect(sources == ["album-1", "album-2", "song"])
        #expect(picks.pick(0, wish: "album-1", ready: sources) == "song")  // no swap
        #expect(picks.sources(["song", "album-1"]) == ["song", "album-1"])  // listed once
    }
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

    static let artwork = Artwork { covers[$0] }

    /// Hello (the device arrived at 100), the press at 101, Allow at 103, the covers at 103.5,
    /// the library at 104: the normal path. The exit is due at 111.1.
    func allowed() -> AppState {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        let env = { (now: Double) in Dependencies(now: { now }, random: { _ in 0 }) }
        _ = reduce(&s, .libraryWords(.appleMusic), env(99))
        _ = reduce(&s, .launch, env(100))
        _ = reduce(&s, .restored(token: 1, ok: false), env(100))
        _ = reduce(&s, .select, env(101))
        _ = reduce(&s, .authDone(token: s.top.token, ok: true), env(103))
        _ = reduce(&s, .firstRunCovers(Self.ids.map { FirstRunAlbum(cover: $0) }), env(103.5))
        let songs = Self.ids.enumerated().map { Track(id: "t\($0.offset)", title: "Song \($0.offset)", artist: "Artist", duration: 200, coverID: $0.element) }
        _ = reduce(&s, .tracksLoaded(token: s.top.token, playlist: s.albumsList, tracks: songs), env(104))
        return s
    }

    func exited(_ s: AppState) -> AppState {
        var s = s
        let at = s.firstRun.exitAt ?? 0
        _ = reduce(&s, .tick, Dependencies(now: { at }, random: { _ in 0 }))
        return s
    }

    func render(_ state: AppState, at time: Double, scale: Int, _ name: String?, screenOnly: Bool = false) throws -> NSBitmapImageRep {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, Self.safe)
            .environment(\.animationTime, time)
            .environment(\.artwork, Self.artwork)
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

    @Test func thePhasesAtProMaxSize() throws {
        let s = allowed()
        #expect(s.top.screen == .yourMusic && s.firstRun.startAt == 103 && s.firstRun.covers.count == 12)
        let exitAt = try #require(s.firstRun.exitAt)
        #expect(abs(exitAt - (103 + FirstRunFlow.read + FirstRunFlow.hold)) < 1e-9)
        let out = exited(s)
        #expect(out.top.screen == .main && out.navMove == .fade)
        let look = PhoneLook(size: Self.proMax, safe: Self.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let shots: [(String, AppState, Double)] = [
            ("music-2s", s, 105), ("music-4s", s, 107), ("music-end", s, 103 + FirstRunFlow.read),
            ("hold", s, 103 + FirstRunFlow.read + 1.5), ("exit-mid", out, exitAt + 0.8), ("menu", out, exitAt + FirstRunFlow.exit + 0.2),
        ]
        for scale in [1, 3] {
            for (name, state, time) in shots {
                let b = try render(state, at: time, scale: scale, "first-run-pro-max-\(name)@\(scale)x.png")
                if name == "music-2s" {  // still dark near the bottom
                    let px = rgb(b, look.screen.midX, look.screen.maxY - 3, scale)
                    #expect(max(px.r, px.g, px.b) < 90)
                }
                if name == "hold" {  // light now
                    let px = rgb(b, look.screen.minX + 4, look.screen.minY + 4, scale)
                    #expect(min(px.r, px.g, px.b) > 180)
                    // The pen's light stays colored on the light screen, as in the mock: no white
                    // rim around "Music" and no white disc at the i dot (MATCH 1090f9f). Nothing
                    // may be lighter than the light screen's top, #f4f8fb (sum 743): 1090f9f had
                    // about 1,400 such points here at 1x, the mock has none.
                    let white = try lighterPoints(b, than: 748, in: look.screen, scale)
                    #expect(white == 0, "\(white) points lighter than the screen at the hold")
                }
            }
        }
    }

    /// Phases 4 to 6 at 60 frames a second, the screen only at 1x, for the frame film. Only
    /// with `SNAPSHOT_DIR` (CI), to keep the plain test run short.
    @Test func theFilmOfPhasesFourToSix() throws {
        guard ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] != nil else { return }
        let s = allowed(), out = exited(s)
        let exitAt = try #require(s.firstRun.exitAt)
        let end = exitAt + FirstRunFlow.exit
        let count = Int(((end - 103) * 60).rounded(.up))
        for k in 0...count {
            let time = 103 + Double(k) / 60
            _ = try render(time < exitAt ? s : out, at: time, scale: 1,
                           String(format: "first-run-film/frame-%04d.png", k), screenOnly: true)
        }
    }
}
