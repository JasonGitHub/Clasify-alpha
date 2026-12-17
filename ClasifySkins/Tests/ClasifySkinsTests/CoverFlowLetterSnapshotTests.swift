import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-308 part 2 (spec fast-spin part 2, mock 2 A): the letter strip on the phone.
///
/// - The glide's closed form (`CoverFlowSpring`) is SwiftUI's own spring (CTO point 4).
/// - Select / Play cut the letter strip with no change of the middle cover (CTO point 3).
/// - A 60 fps film of one spin (`phone-pro-max-cla308-letters-film-<n>.png` at 1x, every frame,
///   and `cla308-letters-film.txt`): a cover in the middle of every frame, the middle albums in
///   their order (CTO point 7 on screen).
/// - The MATCH pictures: Pro Max + SE, White + Blue, 1x + 2x
///   (`phone-<phone>-cla308-letters-<state>-<glass>.png`, `...-1x.png`).
@MainActor
@Suite struct CoverFlowLetterSnapshotTests {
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
            print(String(format: "CLA-308 part 2: spring %.1f -> %.1f at %.1f places/s: largest gap %.5f place", from, to, speed, worst))
            #expect(worst < 0.01)
        }
    }

    // MARK: The library

    /// 60 albums, 12 letters (A to L) of 5 each, so the letter strip has 12 places. Album i has
    /// the plain color `flowColors[i % 12]`: each letter's first album has its own color. Album
    /// 17 has no cover (the notes square).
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

    /// The phone screen with the letter strip as `glide` draws it at `now`. The real strip is
    /// drawn at `realPos` (where the built glide would be: a finger's place stands for it).
    func screen(_ state: AppState, glide: LetterGlide, now: Double, realPos: Double, phone: PocketSnapshotTests.Phone,
                art: Artwork) -> some View {
        var s = state
        s.flowGesture = .drag(start: realPos, travel: 0)
        return PocketSkin(state: s, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, art)
            .environment(\.animationTime, 1)
            .environment(\.letterGlide, glide)
            .environment(\.flowNow, { now })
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

    /// One frame of the spin: the store, the letter strip, and the built glide's place.
    struct SpinFrame {
        let t: Double
        let state: AppState
        let realPos: Double
    }

    /// Cover Flow on "A Album 2", then `steps` fast steps forward (0.05 s apart) from t = 1, the
    /// letter's time-out, and the hand-over, at 60 fps until `end`. The store's ticks run each
    /// frame; the letter glide hears each change of the store's letter strip, as the view does.
    /// `each` sees every frame right after the glide has heard the store (the glide is the one
    /// object of the whole spin, so a frame must be drawn then, not later).
    func spin(steps: Int, back: Int = 0, end: Double, glide: LetterGlide, start: Int = 2,
              each: (SpinFrame) throws -> Void = { _ in }) rethrows -> [SpinFrame] {
        var (s, _) = letterLibrary()
        s.top.sel = start
        var real = CoverFlowSpring(at: Double(start), now: 0)
        var actions: [(Double, Int)] = (0..<steps).map { (1 + Double($0) * 0.05, 1) }
        actions += (0..<back).map { (1 + Double(steps + $0) * 0.05, -1) }
        var frames: [SpinFrame] = []
        var strip = s.coverFlowLetterStrip
        for n in 0...Int(end * 60) {
            let t = Double(n) / 60
            while let next = actions.first, next.0 <= t {
                actions.removeFirst()
                reduceAt(&s, .wheel(next.1), next.0)
                real.retarget(Double(s.top.sel), now: next.0)
            }
            reduceAt(&s, .tick, t)
            // The built glide's drawn place, which the letter strip starts from.
            glide.drawn.note(real.pos(at: t), at: t)
            if s.coverFlowLetterStrip != strip {
                strip = s.coverFlowLetterStrip
                glide.changed(to: strip, in: s, now: t, reduceMotion: false)
            }
            let frame = SpinFrame(t: t, state: s, realPos: glide.realPos(now: t) ?? real.pos(at: t))
            frames.append(frame)
            try each(frame)
        }
        return frames
    }

    /// The film: every frame of a 20-step spin (the phone's letter shows from the 15th step one way, CLA-369) at 60 fps at 1x on the Pro Max, with its list.
    /// Each frame has a cover in the middle (never the empty ground), the middle albums come in
    /// their order, and the spin stops on the store's album.
    @Test func aLetterSpinsFramesAlwaysShowACoverInTheMiddleInOrder() throws {
        let (_, art) = letterLibrary()
        let phone = try #require(PocketSnapshotTests.phones.first { $0.name == "pro-max" })
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let m = PocketMeasures.phone
        let glide = LetterGlide()
        let x = Int(look.screen.minX + Pocket.screenWidth / 2 * look.scale)
        let y = Int(look.screen.minY + (19 + m.flowTop + m.flowSide * 0.3) * look.scale)
        var lines = ["frame t(s) sel letter(pos opacity) real-pos real-hidden middle-album seen-color"]
        var seen: [Int] = []
        var lettered = 0, handedOver = 0, n = 0
        let frames = try spin(steps: 20, end: 3.8, glide: glide) { frame in
            defer { n += 1 }
            let view = screen(frame.state, glide: glide, now: frame.t, realPos: frame.realPos, phone: phone, art: art)
            let image = try picture(view, scale: 1)
            try save(image, "phone-pro-max-cla308-letters-film-\(String(format: "%03d", n))")
            let c = Self.pixel(NSBitmapImageRep(cgImage: image), x, y)  // 1x: points are pixels
            let near = PocketSnapshotTests.flowColors.indices.min { a, b in
                PocketSnapshotTests.distance(c, PocketSnapshotTests.flowColors[a]) < PocketSnapshotTests.distance(c, PocketSnapshotTests.flowColors[b])
            }!
            let letter = glide.letterStrip(now: frame.t)
            let middle = glide.middle(now: frame.t, in: frame.state.coverFlowAlbums).flatMap { album in
                frame.state.coverFlowAlbums.firstIndex { $0.id == album.id }
            } ?? Int(frame.realPos.rounded())
            if letter != nil { lettered += 1 }
            if glide.leftAt != nil { handedOver += 1 }  // fading out over the real strip
            // A cover, or the notes square of the album with no cover: never the screen's ground.
            // While the letter strip fades, the middle is the mix of two covers at its strength.
            let colors = PocketSnapshotTests.flowColors
            var gap = PocketSnapshotTests.distance(c, colors[near])
            if let letter, letter.opacity > 0, letter.opacity < 1 {
                let a = CGFloat(letter.opacity)
                for top in colors {
                    for under in colors {
                        let mix = (top.0 * a + under.0 * (1 - a), top.1 * a + under.1 * (1 - a), top.2 * a + under.2 * (1 - a))
                        gap = min(gap, PocketSnapshotTests.distance(c, mix))
                    }
                }
            }
            #expect(gap < 60 || middle == 17, "frame \(n): no cover in the middle \(c)")
            lines.append(String(format: "%d %.3f %d %@ %.3f %@ %d %d", n, frame.t, frame.state.top.sel,
                                letter.map { String(format: "(%.3f %.2f)", $0.pos, $0.opacity) } ?? "-", frame.realPos,
                                glide.realHidden(now: frame.t) ? "yes" : "no", middle, near))
            seen.append(middle)
        }
        #expect(lettered > 30 && handedOver > 3, "letter frames \(lettered), hand-over frames \(handedOver)")
        #expect(zip(seen, seen.dropFirst()).allSatisfy { $0 <= $1 }, "middle albums go back: \(seen)")
        #expect(seen.last == frames.last?.state.top.sel)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            try lines.joined(separator: "\n").write(toFile: dir + "/cla308-letters-film.txt", atomically: true, encoding: .utf8)
        }
    }

    // MARK: Select and Play cut it

    /// CTO point 3: at the stop the letter strip's middle cover is the store's album at the same
    /// place, so cutting it (Select, Play) leaves the middle cover pixel for pixel as it was. The
    /// side covers change at once from the letter neighbours to the real ones (counted).
    @Test func cuttingTheLetterStripKeepsTheMiddleCover() throws {
        let (_, art) = letterLibrary()
        let glide = LetterGlide()
        let frames = spin(steps: 20, end: 2.8, glide: glide, each: { _ in })  // 0.85 s after the last step: at rest, the letter up
        let last = try #require(frames.last)
        #expect(glide.letterStrip(now: last.t)?.opacity == 1)
        // At rest the letter strip sits exactly on its place, as the real strip does.
        let strip = try #require(last.state.coverFlowLetterStrip)
        #expect(glide.letterStrip(now: last.t)?.pos == Double(strip.place))
        let m = PocketMeasures.phone
        for phone in PocketSnapshotTests.phones where phone.name != "16" {
            let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
            let before = NSBitmapImageRep(cgImage: try picture(
                screen(last.state, glide: glide, now: last.t, realPos: Double(last.state.top.sel), phone: phone, art: art), scale: 2))
            let cut = LetterGlide()  // no letter strip: as right after the cut
            let after = NSBitmapImageRep(cgImage: try picture(
                screen(last.state, glide: cut, now: last.t, realPos: Double(last.state.top.sel), phone: phone, art: art), scale: 2))
            // The middle cover with its reflection, in 2x pixels.
            let left = Int((look.screen.minX + (Pocket.screenWidth - m.flowSide) / 2 * look.scale) * 2)
            let top = Int((look.screen.minY + (19 + m.flowTop) * look.scale) * 2)
            let side = Int(m.flowSide * look.scale * 2)
            var middleDiffers = 0, sideDiffers = 0
            for py in top..<(top + side * 13 / 10) {
                for px in 0..<Int(phone.size.width * 2) {
                    guard Self.pixel(before, px, py) != Self.pixel(after, px, py) else { continue }
                    // The middle cover's 2 pixel border is left out: its half-covered edge pixels
                    // show the side cover behind, which changes at the cut (CI on 4c21e8b: the
                    // middle's right edge column, up to 98 levels, nothing inside it).
                    if px >= left + 2 && px < left + side - 2 { middleDiffers += 1 } else { sideDiffers += 1 }
                }
            }
            print("CLA-308 part 2 \(phone.name): the cut changes \(middleDiffers) middle pixels, \(sideDiffers) side pixels")
            #expect(middleDiffers == 0, "\(phone.name): the middle cover changes at the cut")
            #expect(sideDiffers > 0, "\(phone.name): the side covers should change to the real neighbours")
        }
    }

    /// Codex on #986: Select or Play during the fade after a finger drag (or during a
    /// hand-over) still cuts the letter strip at once.
    @Test func aCutEndsAFadingLetterStripAndAHandOver() {
        for first in [LetterGlide.End.fade, .handOver] {
            let glide = LetterGlide()
            glide.show(CoverFlowLetters.Strip(slots: [0, 5, 10], place: 1), sel: 5, now: 0, reduceMotion: false)
            glide.end(first, sel: 5, now: 1)
            #expect(glide.letterStrip(now: 1.1) != nil, "\(first): fading")
            glide.end(.cut, sel: 5, now: 1.1)
            #expect(glide.letterStrip(now: 1.1) == nil && glide.realPos(now: 1.1) == nil && !glide.running(now: 1.1), "\(first): cut")
        }
    }

    /// Codex on #986: a tap over the letter strip picks the album of the cover seen there, not
    /// the real list's neighbour. Five albums a letter, B's first (5) in the middle.
    @Test func aTapOverTheLetterStripPicksTheCoverSeenThere() {
        let m = PocketMeasures.phone
        let slots = [0, 5, 10, 15]
        #expect(CoverFlowStrip.cover(at: Double(m.flowFirst), letters: slots, pos: 1, measures: m) == 10)  // C's first
        #expect(CoverFlowStrip.cover(at: -Double(m.flowFirst), letters: slots, pos: 1, measures: m) == 0)  // A's first
        #expect(CoverFlowStrip.cover(at: 0, letters: slots, pos: 1, measures: m) == 5)  // the middle: Select
        // The real strip there gives B's neighbours.
        #expect(CoverFlowStrip.cover(at: Double(m.flowFirst), pos: 5, count: 20, measures: m) == 6)
    }

    /// Codex on #986: a finger during the fade-in fades the letter strip out from the strength
    /// it had, with no jump to full.
    @Test func aFadeOutDuringTheFadeInStartsFromTheStrengthShown() throws {
        let glide = LetterGlide()
        glide.show(CoverFlowLetters.Strip(slots: [0, 5, 10], place: 1), sel: 5, now: 0, reduceMotion: false)
        let before = try #require(glide.letterStrip(now: 0.03)).opacity
        glide.end(.fade, sel: 5, now: 0.03)
        let after = try #require(glide.letterStrip(now: 0.03)).opacity
        #expect(abs(after - before) < 1e-9, "fade-out starts at \(after), the fade-in was at \(before)")
        #expect(try #require(glide.letterStrip(now: 0.18)).opacity < before)
        #expect(glide.letterStrip(now: 0.34) == nil)
    }

    /// Codex on #986: a finger during a hand-over ends the hand-over, so the real strip follows
    /// the finger; the letter strip goes on fading out.
    @Test func aFingerDuringAHandOverEndsIt() {
        let glide = LetterGlide()
        glide.show(CoverFlowLetters.Strip(slots: [0, 5, 10], place: 1), sel: 5, now: 0, reduceMotion: false)
        glide.show(CoverFlowLetters.Strip(slots: [0, 5, 10], place: 2), sel: 10, now: 0.5, reduceMotion: false)  // still moving
        glide.end(.handOver, sel: 10, now: 0.55)
        #expect(glide.realPos(now: 0.56) != nil)
        glide.fingerDown()
        #expect(glide.realPos(now: 0.56) == nil)
        #expect(glide.letterStrip(now: 0.56) != nil)
    }

    /// Codex on #986: a wheel step during a hand-over: the hand-over glides on to the new album
    /// from its place, with its speed, and rests there (no jump when it rests).
    @Test func aStepDuringAHandOverRetargetsIt() throws {
        let glide = LetterGlide()
        glide.show(CoverFlowLetters.Strip(slots: [0, 5, 10], place: 1), sel: 5, now: 0, reduceMotion: false)
        glide.show(CoverFlowLetters.Strip(slots: [0, 5, 10], place: 2), sel: 10, now: 0.5, reduceMotion: false)
        glide.end(.handOver, sel: 10, now: 0.55)
        let before = try #require(glide.realPos(now: 0.6))
        glide.moved(to: 11, now: 0.6)
        #expect(glide.real?.target == 11)
        #expect(abs(try #require(glide.realPos(now: 0.6)) - before) < 1e-9, "the place goes on, with no jump")
        #expect(glide.realPos(now: 3) == nil)  // at rest: the built strip draws it at 11
    }

    /// Designer 2 on #986: the name lines come from one strip at a time: the letter strip while
    /// it comes and shows, the real strip again as it fades out (no cross-fade of two names).
    @Test func theNameLinesComeFromOneStrip() {
        let glide = LetterGlide()
        #expect(!glide.namesFromLetters)
        glide.show(CoverFlowLetters.Strip(slots: [0, 5, 10], place: 1), sel: 5, now: 0, reduceMotion: false)
        #expect(glide.namesFromLetters)  // also during the 0.15 s fade-in
        glide.end(.handOver, sel: 5, now: 1)
        #expect(!glide.namesFromLetters)
    }

    // MARK: The MATCH pictures

    /// The spec's states, on the Pro Max and the SE, White and Blue, 1x and 2x.
    @Test func theLetterStripsStates() throws {
        let (_, art) = letterLibrary()
        let lastStep = 1 + 19 * 0.05
        for phone in PocketSnapshotTests.phones where phone.name != "16" {
            for glass in [ScreenGlass.white, .blue] {
                func shoot(_ name: String, _ frame: SpinFrame, _ g: LetterGlide) throws {
                    var s = frame.state
                    s.screenGlass = glass
                    let view = screen(s, glide: g, now: frame.t, realPos: frame.realPos, phone: phone, art: art)
                    let file = "phone-\(phone.name)-cla308-letters-\(name)-\(glass.rawValue.lowercased())"
                    try save(try picture(view, scale: 2), file)
                    try save(try picture(view, scale: 1), file + "-1x")
                }
                // One spin; each state is drawn at its frame, while the glide is at that moment.
                let glide = LetterGlide()
                var came: Double?, left: Double?, taken: Set<String> = []
                func once(_ name: String, _ frame: SpinFrame, when: Bool) throws {
                    guard when, taken.insert(name).inserted else { return }
                    try shoot(name, frame, glide)
                }
                _ = try spin(steps: 20, end: 3.8, glide: glide) { f in
                    let shows = glide.letterStrip(now: f.t) != nil
                    if shows && came == nil { came = f.t }
                    if glide.leftAt != nil && left == nil { left = f.t }
                    try once("rest", f, when: f.t >= 0.5)
                    try once("fade-in", f, when: came.map { f.t >= $0 + 0.07 } ?? false)
                    try once("mid-spin-a", f, when: f.t >= lastStep - 0.2)
                    try once("mid-spin-b", f, when: taken.contains("mid-spin-a") && f.t >= lastStep - 0.2 + 1.0 / 60)
                    try once("stop-letter-up", f, when: f.t >= lastStep + 0.8)
                    try once("fade-out", f, when: left.map { f.t >= $0 + 0.15 } ?? false)
                    try once("after", f, when: f.t >= 3.4)
                }
                #expect(taken.count == 7, "\(phone.name): states drawn \(taken.sorted())")
                // The letter up at the last letter (a long spin forward), and at the first (back).
                for (name, steps, back, start) in [("last-letter", 70, 0, 2), ("first-letter", 0, 70, 40)] {
                    let g = LetterGlide()
                    var last: SpinFrame?
                    _ = spin(steps: steps, back: back, end: 1 + 70 * 0.05 + 0.5, glide: g, start: start) { f in
                        if g.letterStrip(now: f.t) != nil { last = f }
                    }
                    let frame = try #require(last, "\(name): the letter showed")
                    _ = g.letterStrip(now: frame.t)
                    try shoot(name, frame, g)
                }
            }
        }
    }
}

