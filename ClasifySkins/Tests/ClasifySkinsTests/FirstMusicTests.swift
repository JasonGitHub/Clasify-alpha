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

    @Test func theMusicPathIsJasonsHandwriting() {
        // `MUS` of mock chip 6: his handwriting, then his i dot (a short dash).
        #expect(FirstMusic.musicPath.hasPrefix("M24.8 57.7 C28.7 54.7 39.7 46.1 48.3 39.8"))
        #expect(FirstMusic.musicPath.hasSuffix("C584.9 224.7 594.7 215.3 598.2 212.8 M494.8 87.3 L496.8 86.3"))
        let length = FirstMusic.shape.length
        #expect(length > 2500 && length < 2700)  // ~2592
        #expect(FirstMusic.shape.mainLength < length && length - FirstMusic.shape.mainLength < 2.3)
    }

    /// Covers flow (mock chip 10 `flow()`, glossy cards chip 11): 70 + 30 z units a second right
    /// to left, fading in over 0.5 s from 0.5 s (or from their birth), gone past x -60.
    @Test func theCoversFlowAsInTheMock() {
        let slot = FirstRunPicks.slots[10]
        #expect(slot.born > FirstRunPicks.w0)
        #expect(FirstMusic.fadeIn(slot, at: slot.born) == 0 && close(FirstMusic.fadeIn(slot, at: slot.born + 0.25), 0.5))
        #expect(FirstMusic.fadeIn(slot, at: slot.born + 0.5) == 1)
        let early = FirstRunPicks.slots[0]  // born before 0.5 s: already across the screen, fades in from 0.5 s
        #expect(early.born < FirstRunPicks.w0 && FirstMusic.fadeIn(early, at: 0.5) == 0 && FirstMusic.fadeIn(early, at: 1.0) == 1)
        #expect(close(early.x(at: 0.5), 650 - (70 + 30 * early.z) * (0.5 - early.born)))
        #expect(FirstRunPicks.slots.allSatisfy { $0.size / 2 >= 13 && $0.size / 2 <= 20 })  // points
    }

    /// Glossy cards (chip 11 `flow()`): size (26 + 14 z) x (.82 + .3 (1 - x/600)), alpha
    /// (.9 + .1 z) x fade-in x soft screen edges (80 units), yaw = clamp(angle x 2.4 +
    /// .28 sin(.9 t + 1.7 k), +-1), sheen at (x - 330 + 60 z) / 170.
    @Test func theCardsAsInTheMock() {
        let k = 10, slot = FirstRunPicks.slots[k], t = slot.born + 3, x = slot.x(at: t)
        let look = FirstMusic.cardLook(slot, index: k, t: t, x: x, angle: 0.1)
        #expect(close(look.size, (26 + 14 * slot.z) * (0.82 + 0.3 * (1 - x / 600))))
        #expect(close(look.yaw, 0.24 + 0.28 * sin(0.9 * t + 17)) && close(look.sheen, (x - 330 + 60 * slot.z) / 170))
        #expect(close(look.alpha, (0.9 + 0.1 * slot.z) * FirstHello.smooth(x / 80) * FirstHello.smooth((600 - x) / 80)))
        #expect(FirstMusic.cardLook(slot, index: k, t: t, x: 0, angle: 0).alpha == 0)  // soft at the edges
        #expect(FirstMusic.cardLook(slot, index: k, t: t, x: 600, angle: 0).alpha == 0)
        #expect(FirstMusic.cardLook(slot, index: k, t: t, x: x, angle: 2).yaw == 1)  // at most 1 radian
        let left = FirstMusic.cardLook(slot, index: k, t: t, x: 40, angle: 0).size, right = FirstMusic.cardLook(slot, index: k, t: t, x: 560, angle: 0).size
        #expect(left > right)  // it grows as it comes forward
    }

    /// The shadow is made once per slot (no blur per frame): the blurred square fills the middle
    /// and fades out to nothing inside the sprite's edge.
    @Test @MainActor func theCardShadowIsMadeOnce() throws {
        let sprite = try #require(FirstMusic.shadowSprite(z: 0.5, size: 33))
        #expect(abs(sprite.pad - (1.5 * 4.75 + 1)) < 1e-9)
        let w = sprite.image.width, h = sprite.image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = try #require(CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(sprite.image, in: CGRect(x: 0, y: 0, width: w, height: h))
        func alpha(_ x: Int, _ y: Int) -> UInt8 { bytes[(y * w + x) * 4 + 3] }
        #expect(alpha(w / 2, h / 2) > 240 && alpha(0, 0) < 3 && alpha(1, h / 2) < 20)
        #expect(FirstMusic.shadows.count == 90 && FirstMusic.shadows.allSatisfy { $0 != nil })
    }

    @Test func thePenWritesFrom1_15sFor3_2s() {
        #expect(FirstMusic.written(at: 1.15) == 0 && FirstMusic.written(at: 0.5) == 0)
        #expect(FirstMusic.written(at: FirstRunFlow.read - 1.45) == 1)
        #expect(FirstMusic.written(at: 3) > 0.1 && FirstMusic.written(at: 3) < 0.9)
        // The i dot comes last.
        #expect(FirstMusic.dot(at: 4.0) == 0 && close(FirstMusic.dot(at: FirstRunFlow.read - 1.45), 1, 1e-6))
    }

    @Test func theScreenTurnsLightAndTheTextTurnsDark() {
        #expect(FirstMusic.light(at: 1.8) == 0 && close(FirstMusic.light(at: FirstRunFlow.read + 1), 1))
        #expect(FirstMusic.blend(at: 1.6) == 0 && FirstMusic.blend(at: FirstRunFlow.read + 1) == 1)
        #expect(FirstMusic.tone(at: 2) == 0 && FirstMusic.tone(at: FirstRunFlow.read + 1) == 1)
        let half = (1...600).map { Double($0) / 100 }.first { FirstMusic.tone(at: $0) >= 0.5 }!
        #expect(half > 3 && half < 5)
        // The color snaps: it is all on one side of the turn within 0.2 s of the middle.
        #expect(FirstMusic.tone(at: half - 0.2) < 0.5 && FirstMusic.tone(at: half + 0.2) > 0.5)
    }

    /// A press while Hello's camera still moves (the tip shows at 3.0 s, the camera rests later):
    /// the first Music frame has the word at the scale and place of the last Hello frame.
    @Test(arguments: [3.0, 3.5, 4.0, 6.0, 20.0])
    func theWordDoesNotJumpAtAllow(helloTime: Double) {
        let height = PocketMeasures.phone.screenHeight
        var flow = FirstRunFlow(startAt: 200 + FirstHello.opening + helloTime)
        flow.openingAt = 200
        #expect(abs(FirstMusic.helloTime(flow, helloAt: 200) - helloTime) < 1e-9)
        let hello = FirstHello.camera(at: helloTime, screenHeight: height)
        let music = FirstMusic.letGoCamera(FirstMusic.letGo(at: 0), helloTime: FirstMusic.helloTime(flow, helloAt: 200), screenHeight: height)
        #expect(abs(music.scale - hello.scale) < 1e-9)
        #expect(abs(music.offset.width - hello.offset.width) < 1e-9 && abs(music.offset.height - hello.offset.height) < 1e-9)
        // And it comes to rest at scale 1 with no offset.
        let rest = FirstMusic.letGoCamera(FirstMusic.letGo(at: 1.1), helloTime: helloTime, screenHeight: height)
        #expect(abs(rest.scale - 1) < 1e-9 && abs(rest.offset.width) < 1e-9 && abs(rest.offset.height) < 1e-9)
        // A Hello with no opening (a later Hello): its time starts at Hello.
        var later = FirstRunFlow(startAt: 300 + helloTime)
        later.openingAt = 100
        #expect(abs(FirstMusic.helloTime(later, helloAt: 300) - helloTime) < 1e-9)
    }

    @Test func theSilkSlowsToAboutHalfSpeedInTheHold() {
        let set = FirstRunFlow.setMin  // "You’re all set": the silk slows from 0.3 s before it
        #expect(FirstMusic.silkClock(100, t: set - 0.3, setAt: set) == 100)  // full speed until then
        #expect(FirstMusic.silkClock(100, t: set, setAt: set) < 100)
        let step = FirstMusic.silkClock(130.01, t: set + 30.01, setAt: set) - FirstMusic.silkClock(130, t: set + 30, setAt: set)
        #expect(close(step / 0.01, 0.45, 0.01))
    }

    @Test func theExitFadesTheFlowOutAndTheMenuIn() {
        let exit = 200.0
        #expect(FirstMusic.fade(at: 199, exitAt: nil) == 1 && FirstMusic.fade(at: 199, exitAt: exit) == 1)
        // Covers flow: the covers, the silk and the line out in 0.6 s; the word from +0.2 s in
        // 1.0 s; the main menu in from +1.0 s in 1.15 s, full at the end of `FirstRunFlow.exit`.
        #expect(FirstMusic.fade(at: exit + 0.6, exitAt: exit) == 0 && close(FirstMusic.fade(at: exit + 0.3, exitAt: exit), 0.5))
        #expect(FirstMusic.wordFade(at: exit + 0.2, exitAt: exit) == 1 && close(FirstMusic.wordFade(at: exit + 0.7, exitAt: exit), 0.5))
        #expect(FirstMusic.wordFade(at: exit + 1.2, exitAt: exit) == 0 && FirstMusic.wordFade(at: 199, exitAt: nil) == 1)
        #expect(close(FirstMusic.menu(at: exit + 1.0, exitAt: exit), 0) && close(FirstMusic.menu(at: exit + FirstRunFlow.exit, exitAt: exit), 1))
        #expect(close(FirstMusic.menu(at: exit + 1.0 + 0.575, exitAt: exit), 0.5))
    }

    /// Issue #1161: `over` pauses the timeline at doneAt + 0.05 s, and a paused timeline keeps its
    /// last frame date. When no frame came in [doneAt, doneAt + 0.05) (frame steps over 50 ms), that
    /// date is before doneAt: the scene (the word, the light screen's tint) stayed under every
    /// screen. Once `over`, the flow draws nothing, whatever the date.
    @Test func theFlowDrawsNothingOnceItsTimelineIsOver() throws {
        let flow = FirstRunFlow(startAt: 100)  // never ready: "You’re all set" at the 12 s cap
        let exit = try #require(flow.exitAt), done = try #require(flow.doneAt)
        #expect(close(done - exit, FirstRunFlow.exit))
        // The welcome itself is unchanged: from Allow to doneAt, with the timeline running.
        #expect(FirstMusic.drawsScene(now: 100, flow: flow, over: false))
        #expect(FirstMusic.drawsScene(now: exit + 1.0, flow: flow, over: false))  // the word still fading
        #expect(!FirstMusic.drawsScene(now: done, flow: flow, over: false))
        #expect(!FirstMusic.drawsScene(now: 100, flow: FirstRunFlow(), over: false))  // before Allow
        // The device shots' fault: paused on a last frame before doneAt.
        #expect(!FirstMusic.drawsScene(now: exit + 1.0, flow: flow, over: true))
        #expect(!FirstMusic.drawsScene(now: done - 0.01, flow: flow, over: true))
        #expect(!FirstMusic.drawsScene(now: done + 1, flow: flow, over: true))
        // Reduce Motion draws through the same gate (its still scene is inside `scene`). Snapshots
        // (`animationTime`) never set `over` (its task returns with a fixed time): the date alone,
        // as before.
    }

    @Test func theBottomLineSaysAllSetOnceWithAShortDip() {
        var flow = FirstRunFlow(startAt: 100)
        // Before the library: "Getting your music", in from 0.7 s over 0.45 s.
        #expect(FirstMusic.line(at: 100.5, flow) == ("Getting your music", 0))
        #expect(close(FirstMusic.line(at: 101.15, flow).opacity, 1))
        #expect(FirstMusic.line(at: 111.7, flow) == ("Getting your music", 1))
        // Never ready: the cap says "You’re all set" at 12 s, through the 0.36 s dip.
        #expect(FirstMusic.line(at: 112, flow).opacity < 0.01 && FirstMusic.line(at: 112.05, flow).words == "You’re all set")
        // Ready in the writing (3 s): the words switch at `setMin` (4.95 s), through the dip.
        func ready(_ at: Double) { flow.libraryAt = at; flow.playlistsAt = at; flow.allAt = at; flow.menuCoversAt = at }
        ready(103)
        #expect(FirstMusic.line(at: 104.75, flow) == ("Getting your music", 1))
        #expect(FirstMusic.line(at: 104.9, flow).words == "Getting your music")
        #expect(FirstMusic.line(at: 104.95, flow).opacity < 0.01)
        #expect(FirstMusic.line(at: 105.0, flow).words == "You’re all set")
        #expect(close(FirstMusic.line(at: 105.15, flow).opacity, 1))
        // Ready late (10 s): no dip before it (it was not known); the words switch 0.18 s after it.
        ready(110)
        #expect(FirstMusic.line(at: 110, flow).words == "Getting your music" && close(FirstMusic.line(at: 110, flow).opacity, 1))
        #expect(FirstMusic.line(at: 110.2, flow).words == "You’re all set")
        // A failed read: never "You’re all set"; the line fades out with the flow from `setMin`.
        var failed = FirstRunFlow(startAt: 100)
        failed.failedAt = 104
        #expect(FirstMusic.line(at: 104.9, failed) == ("Getting your music", 1))
        #expect(close(FirstMusic.line(at: 105.6, failed).opacity, 0))
    }

    /// A flowing cover rides the silk's slowed wave clock through the hold and the exit
    /// (Designer 2, 12-19), so it stays on its line; before the slowdown both clocks are one.
    @Test @MainActor func aCoverStaysOnItsSilkLine() {
        let slot = FirstRunPicks.slots[0], set = 6.0, clock = 9.0
        for t in [5.0, 5.8, 6.5, 7.5, 8.5] {
            let waves = FirstMusic.silkClock(clock + t, t: t, setAt: set)
            let on = FirstMusic.onWave(slot, x: 300, waves: waves)
            #expect(abs(on.y - FirstHello.ribbon(slot.lane, slot.across, x: 300, clock: waves)) < 1e-9)
            if t < set - 0.3 { #expect(waves == clock + t) } else if t > set { #expect(waves < clock + t - 0.05) }
        }
    }

    @Test @MainActor func aSlotKeepsItsCoverWhenALaterReadPushesItOutOfTheList() {
        let picks = FirstMusicPicks()
        let first = picks.frame(at: 1, covers: ["song"], ready: ["song"])
        #expect(first.count == 1 && first[0].cover == "song")
        // The small read came later, went first and cut the list: "song" left it.
        let sources = picks.sources(["album-1", "album-2"])
        #expect(sources == ["album-1", "album-2", "song"])
        let later = picks.frame(at: 1.1, covers: ["album-1", "album-2"], ready: Set(sources))
        #expect(later.first { $0.slot == first[0].slot }?.cover == "song")  // no swap
        let again = picks.sources(["song", "album-1"])  // "song" listed once, the list first
        #expect(Array(again.prefix(2)) == ["song", "album-1"] && again.filter { $0 == "song" }.count == 1)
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

    @Test func thePhasesAtProMaxSize() throws {
        let s = allowed(ready: 104)
        #expect(s.top.screen == .yourMusic && s.firstRun.startAt == 103 && s.firstRun.covers.count == 12)
        #expect(abs((s.firstRun.readyAt ?? 0) - 104) < 1e-9)
        let exitAt = try #require(s.firstRun.exitAt)
        #expect(abs(exitAt - (103 + FirstRunFlow.setMin + FirstRunFlow.doorsAfter)) < 1e-9)
        // Never ready: the cap.
        #expect(abs((allowed().firstRun.exitAt ?? 0) - (103 + FirstRunFlow.setCap + FirstRunFlow.doorsAfter)) < 1e-9)
        let out = exited(s)
        #expect(out.top.screen == .main && out.navMove == .fade)
        let look = PhoneLook(size: Self.proMax, safe: Self.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let shots: [(String, AppState, Double)] = [
            ("music-2s", s, 105), ("music-3.5s", s, 106.5), ("music-end", s, 103 + FirstRunFlow.read),
            ("line-switch-before", s, 103 + FirstRunFlow.setMin - 0.2), ("line-switch-after", s, 103 + FirstRunFlow.setMin + 0.2),
            ("hold", s, exitAt - 0.05), ("exit-mid", out, exitAt + 0.8), ("menu", out, exitAt + FirstRunFlow.exit + 0.2),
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
                    // disc at the i dot (MATCH 1090f9f). v2: the tiles have white frames, so only
                    // the i dot's light is read: nothing there may be lighter than #f4f8fb.
                    let dot = CGPoint(x: look.screen.minX + FirstMusic.origin.x + FirstMusic.dotAt.x * 0.37,
                                      y: look.screen.minY + FirstMusic.origin.y + FirstMusic.dotAt.y * 0.37)
                    let white = try lighterPoints(b, than: 748, in: CGRect(x: dot.x - 6, y: dot.y - 6, width: 12, height: 12), scale)
                    #expect(white == 0, "\(white) points lighter than the screen at the i dot")
                }
            }
        }
    }

    /// Covers flow MATCH: the flow at 2 s, 3.5 s, the end of the writing and 7 s for the four
    /// library sizes, 1x and 3x. The covers loop through the albums: a small library comes round
    /// again, never the same album next to itself on a wave.
    @Test(arguments: [15, 60, 185, 400])
    func theLibrarySizes(albums: Int) throws {
        let s = allowed(albums: albums)
        #expect(s.firstRun.covers.count == min(albums, FirstRunFlow.coverLimit))
        for scale in [1, 3] {
            for (name, time) in [("2s", 105.0), ("3.5s", 106.5), ("end", 103 + FirstRunFlow.writeDone), ("7s", 110.0)] {
                _ = try render(s, at: time, scale: scale, "covers-flow/albums-\(albums)-\(name)@\(scale)x.png")
            }
        }
    }

    /// The word stays at full strength until 0.2 s after the fade starts (no dim after "You’re all
    /// set"), then fades out in one fall. Read at the middle of the pen line, with no covers (none
    /// in memory), as its distance from the screen under it (the same point once all is gone).
    /// Ready at 10 s: the screen is fully light by then (6.4 s), so only the word changes.
    @Test func theWordStaysFullUntilItsOneFade() throws {
        let s = allowed(ready: 113)
        let set = try #require(s.firstRun.allSetAt), doors = try #require(s.firstRun.exitAt)
        #expect(abs(set - 113) < 1e-9 && abs(doors - set - FirstRunFlow.doorsAfter) < 1e-9)
        let look = PhoneLook(size: Self.proMax, safe: Self.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let shape = FirstMusic.shape
        let a = shape.point(at: shape.mainLength * 0.55)
        let x = look.screen.minX + FirstMusic.origin.x + a.x * FirstMusic.scale
        let y = look.screen.minY + FirstMusic.origin.y + a.y * FirstMusic.scale
        let none = Artwork { _ in nil }
        let bare = rgb(try render(s, at: doors + 1.25, scale: 1, nil, artwork: none), x, y, 1)
        func ink(_ time: Double) throws -> Int {
            let c = rgb(try render(s, at: time, scale: 1, nil, artwork: none), x, y, 1)
            return abs(c.r - bare.r) + abs(c.g - bare.g) + abs(c.b - bare.b)
        }
        let full = try ink(set)
        #expect(full > 60, "the pen line at \(x), \(y): \(full)")
        var held: [Int] = []
        for k in 0...Int(((doors + 0.2 - set) / 0.1).rounded()) { held.append(try ink(set + Double(k) * 0.1)) }
        print("covers flow ink from all set to doors + 0.2 s:", held)
        #expect(held.allSatisfy { abs($0 - full) <= 6 })
        var fall: [Int] = []
        for k in 0...10 { fall.append(try ink(doors + 0.2 + Double(k) * 0.1)) }
        print("covers flow ink from doors + 0.2 s, 0.1 s steps:", fall)
        // The word's own strength falls in one fall from 0.2 s after the exit.
        let strength = (0...10).map { FirstMusic.wordFade(at: doors + 0.2 + Double($0) * 0.1, exitAt: doors) }
        #expect(zip(strength, strength.dropFirst()).allSatisfy { $1 < $0 } && strength.last! < 1e-9)
        // The point under the pen also changes as the silk leaves from under the word (0.6 s from
        // the exit, the mock's draw order): CI read 220, 225, 245, 234, 202 at 0.1 s steps. Allow
        // that small rise in the first 0.3 s only; after it the ink falls to nothing.
        #expect(fall.prefix(4).allSatisfy { $0 <= full + 30 })
        #expect(zip(fall.dropFirst(3), fall.dropFirst(4)).allSatisfy { $1 <= $0 + 2 } && fall.last! <= 3)
    }

    /// The MATCH films (screen only, 1x), glossy cards with detailed covers (`textured`): ready at
    /// 3 s and 10 s with 400 and 15 albums, and never (the 12 s cap) with 400. 20 frames a second
    /// while the cards cross the middle (2.5 to 4 s: the sheen), around "You’re all set" (±0.5 s)
    /// and from the fade's start to its end + 0.05 s, 4 a second elsewhere; 3x stills at 3 s and
    /// the end of the writing. Only with `SNAPSHOT_DIR` (CI), to keep the plain test run short.
    @Test(arguments: zip([3.0, 10.0, 3.0, 10.0, -1.0], [400, 400, 15, 15, 400]))
    func theFilms(ready: Double, albums: Int) throws {
        guard ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] != nil else { return }
        let s = allowed(albums: albums, ready: ready < 0 ? nil : 103 + ready), out = exited(s)
        let set = try #require(s.firstRun.allSetAt), doors = try #require(s.firstRun.exitAt)
        let end = doors + FirstRunFlow.exit + 0.05
        let steps = Array(stride(from: 103.0, through: end, by: 0.25)) + Array(stride(from: 105.5, through: 107, by: 0.05))
            + Array(stride(from: set - 0.5, through: set + 0.5, by: 0.05)) + Array(stride(from: doors, through: end, by: 0.05))
        let times = Set(steps.map { ($0 * 100).rounded() / 100 }).sorted()
        let name = (ready < 0 ? "never" : "ready-\(Int(ready))s") + "-\(albums)-albums"
        for time in times {
            _ = try render(time < doors ? s : out, at: time, scale: 1,
                           String(format: "glossy-cards/film-\(name)/t-%06.2f.png", time - 103), screenOnly: true,
                           artwork: Self.texturedArtwork)
        }
        for (still, time) in [("3s", 106.0), ("end", 103 + FirstRunFlow.writeDone)] {
            _ = try render(s, at: time, scale: 3, "glossy-cards/\(name)-\(still)@3x.png", artwork: Self.texturedArtwork)
        }
    }
}

/// Set 139 fault 1: the flow asks for its covers until they have faded out (the exit + 0.6 s), then
/// for none: each lookup of a cover the cache dropped started a load (~1700 a second in 139).
@Test func theFlowAsksForNoCoverOnceTheCoversFadedOut() {
    #expect(FirstMusic.asksCovers(at: 50, exitAt: nil))
    #expect(FirstMusic.asksCovers(at: 100, exitAt: 100))
    #expect(FirstMusic.asksCovers(at: 100.59, exitAt: 100))
    #expect(!FirstMusic.asksCovers(at: 100.61, exitAt: 100))
    #expect(!FirstMusic.asksCovers(at: 102, exitAt: 100))
}
