import ClasifyCore
import QuartzCore
import SwiftUI

/// iPhone first run "Fade in", phases 4 to 6 (mock 26 `ym()`, `flow()`, `pen()`; Jason's build OK
/// 05:55 JST 12-18). After Allow, Hello lets go of its light into the silk; a pen of light writes
/// "Music"; the person's covers ride the silk and fly onto the pen line in writing order, the i dot
/// last; the screen turns light. Then a calm hold, and the exit: all fades out and the main menu
/// fades in. Times `t` are seconds since Allow (`FirstRunFlow.startAt`). Positions of the covers
/// are the mock's canvas pixels (2 a unit), as `FirstHello.ribbon`.
enum FirstMusic {
    static let read = FirstRunFlow.read
    /// The covers on the silk start here (`W0`); a cover flies 0.75 s from the silk to its place
    /// (`FLY`) and rides the silk at 95 px a second (`RIDE`).
    static let w0 = 0.5, fly = 0.75, ride = 95.0
    /// "Music" at 0.37 of its path size (`SM`), placed by `MX`, `MY`; a tile every 5.6 x 0.78 px
    /// of the scaled line (`MTS`).
    static let scale = 0.37, tileSize = 5.6
    static let origin = CGPoint(x: 150 - 311.5 * 0.37, y: 142 - 127 * 0.37)

    /// "Music" in script (`MUS`). A STAND-IN, traced from a stock picture: Designer 2 draws our own
    /// in the same style, and it replaces this one constant before release. The last part is the
    /// i dot.
    static let musicPath = "M35 128 C22 130 18 100 30 80 C40 60 55 36 62 36 C70 36 68 80 66 100 C62 150 40 200 26 234 C22 244 30 236 34 226 C45 190 70 120 100 70 C115 45 135 20 145 21 C165 22 166 70 165 110 C163 160 145 200 135 216 C128 224 128 205 140 175 C160 120 195 60 220 40 C235 28 255 20 262 30 C274 50 272 120 272 160 C272 200 260 225 244 232 C236 234 238 215 250 196 C262 180 280 160 290 150 C285 170 280 195 290 197 C300 198 320 175 338 150 C336 170 334 190 340 197 C350 200 380 185 410 145 C405 165 420 185 418 205 C416 222 395 222 396 210 C398 200 430 185 460 168 C470 160 478 150 482 143 C476 165 462 200 462 205 C470 200 500 185 525 170 C535 160 545 140 558 138 C570 137 575 150 565 150 C550 150 528 160 527 185 C527 205 545 210 560 205 C580 198 595 188 605 180 M475 101 L477 100"

    // MARK: The path

    /// The word's line (`MP`), its i dot (`MPD`), and a fine polyline of both for lengths
    /// (`getTotalLength`, `getPointAtLength`), in path units.
    struct Shape {
        var main = Path(), dot = Path()
        var points: [CGPoint] = [], along: [Double] = []
        var mainLength = 0.0
        var length: Double { along.last ?? 0 }

        /// The point at `s` along the whole path (the moves between parts do not count).
        func point(at s: Double) -> CGPoint {
            let s = min(max(s, 0), length)
            var lo = 0, hi = along.count - 1
            while hi - lo > 1 {
                let m = (lo + hi) / 2
                if along[m] < s { lo = m } else { hi = m }
            }
            let span = along[hi] - along[lo]
            let f = span > 0 ? CGFloat((s - along[lo]) / span) : 0
            let a = points[lo], b = points[hi]
            return CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
        }
    }

    static let shape: Shape = parse(musicPath)

    /// Reads the path's absolute M, C and L commands.
    static func parse(_ d: String) -> Shape {
        var shape = Shape()
        var numbers: [Double] = [], command: Character = "M", parts = 0
        var current = CGPoint.zero, number = ""
        var main = Path(), dot = Path()
        func add(_ p: CGPoint) {
            if let last = shape.points.last, let length = shape.along.last {
                shape.along.append(length + Double(hypot(p.x - last.x, p.y - last.y)))
            } else {
                shape.along.append(0)
            }
            shape.points.append(p)
        }
        func flush() {
            if !number.isEmpty, let v = Double(number) { numbers.append(v) }
            number = ""
        }
        func run() {
            switch command {
            case "M" where numbers.count >= 2:
                current = CGPoint(x: numbers[0], y: numbers[1])
                parts += 1
                if parts == 1 { main.move(to: current) } else { dot.move(to: current) }
                if shape.points.isEmpty { add(current) } else {
                    shape.mainLength = shape.length
                    shape.points.append(current)  // a move: no length
                    shape.along.append(shape.length)
                }
            case "L" where numbers.count >= 2:
                let p = CGPoint(x: numbers[0], y: numbers[1])
                if parts == 1 { main.addLine(to: p) } else { dot.addLine(to: p) }
                add(p)
                current = p
            case "C" where numbers.count >= 6:
                let c1 = CGPoint(x: numbers[0], y: numbers[1]), c2 = CGPoint(x: numbers[2], y: numbers[3])
                let end = CGPoint(x: numbers[4], y: numbers[5])
                if parts == 1 { main.addCurve(to: end, control1: c1, control2: c2) } else { dot.addCurve(to: end, control1: c1, control2: c2) }
                for i in 1...64 { add(FirstHello.bezier(current, c1, c2, end, CGFloat(i) / 64)) }
                current = end
            default: break
            }
            numbers = []
        }
        for ch in d {
            if ch == "M" || ch == "C" || ch == "L" {
                flush(); run(); command = ch
            } else if ch == " " || ch == "," {
                flush()
            } else {
                number.append(ch)
            }
        }
        flush(); run()
        if parts < 2 { shape.mainLength = shape.length }
        shape.main = main
        shape.dot = dot
        return shape
    }

    /// The mock's seeded random numbers (`s = s * 16807 % 2147483647`).
    struct Seeded {
        var s: Int64
        mutating func next() -> Double {
            s = s * 16807 % 2_147_483_647
            return Double(s) / 2_147_483_647
        }
    }

    // MARK: The tiles (`MSL`) and the covers on the silk (`AMB`)

    /// One cover's place on the pen line: `u` its share of the path, `x`, `y` (px) and its turn,
    /// when it lands (`arrive`), where it leaves the silk (`xd`), its silk band (`lane`, `f`) and
    /// its cover (`cover`, an index into the person's covers).
    struct Tile {
        var u: Double, x: Double, y: Double, angle: Double, dot: Bool
        var r: Double, lane: Int, f: Double, cover: Int
        var arrive = 0.0, xd = 0.0
    }

    static let tiles: [Tile] = {
        let total = shape.length
        let n = Int(total * scale / (tileSize * 0.78))
        var rnd = Seeded(s: 5), out: [Tile] = []
        for i in 0..<n {
            let u = (Double(i) + 0.5) / Double(n)
            let a = shape.point(at: total * u), b = shape.point(at: max(0, total * u - 1)), c = shape.point(at: min(total, total * u + 1))
            var angle = atan2(Double(c.y - b.y), Double(c.x - b.x))
            angle = ((angle + .pi / 2).truncatingRemainder(dividingBy: .pi) + .pi).truncatingRemainder(dividingBy: .pi) - .pi / 2
            let x = 2 * (Double(origin.x) + Double(a.x) * scale), y = 2 * (Double(origin.y) + Double(a.y) * scale)
            let dot = abs(Double(a.x) - 476) < 5 && a.y < 110
            let r = rnd.next(), lane = rnd.next() < 0.5 ? 0 : 1, f = 0.2 + 0.6 * rnd.next()
            out.append(Tile(u: u, x: x, y: y, angle: angle, dot: dot, r: r, lane: lane, f: f, cover: i * 7 + 3))
        }
        // The i dot: one cover that drops in last.
        if !out.contains(where: \.dot) {
            out.append(Tile(u: 1, x: 2 * (Double(origin.x) + 476 * scale), y: 2 * (Double(origin.y) + 100.5 * scale), angle: 0, dot: true,
                            r: 0.5, lane: 0, f: 0.5, cover: 5))
        }
        return out.map { tile in
            var tile = tile
            tile.arrive = (tile.dot ? read - 0.25 : 1.6 + tile.u * (read - 1.9)) + (tile.r - 0.5) * 0.1
            tile.xd = min(600, tile.x + 70 + 60 * tile.r)
            return tile
        }
    }()

    /// A cover that rides the silk across the screen and fades before the end of the writing.
    struct Ambient {
        var born: Double, band: Int, f: Double, x0: Double, z: Double, cover: Int
    }

    static let ambient: [Ambient] = {
        var rnd = Seeded(s: 9)
        return (0..<26).map { i in
            let born = w0 + Double(i) * (read - 1.4) / 26
            let band = rnd.next() < 0.5 ? 0 : 1, f = rnd.next() < 0.5 ? 0.15 : 0.85
            let x0 = 560 + 80 * rnd.next(), z = 0.25 + 0.3 * rnd.next()
            return Ambient(born: born, band: band, f: f, x0: x0, z: z, cover: i * 11 + 5)
        }
    }()

    // MARK: Times

    /// When a tile first shows: it comes in on the silk (`born` in `flow()`).
    static func shows(_ c: Tile) -> Double {
        let td = c.arrive - fly, ts = td - (600 - c.xd) / ride
        return max(ts, w0 + 0.1 + c.r * 0.6)
    }

    static func clamp(_ x: Double) -> Double { min(max(x, 0), 1) }
    static func out3(_ x: Double) -> Double { 1 - pow(1 - clamp(x), 3) }

    /// How much of "Music" is written (`pen()`): the hello hand, from 1.15 s to the writing's end.
    static func written(at t: Double) -> Double { FirstHello.hand(clamp((t - 1.15) / (read - 1.9))) }
    /// The i dot comes in as the pen ends.
    static func dot(at t: Double) -> Double { FirstHello.smooth((written(at: t) - 0.965) / 0.035) }
    /// Hello lets go of its light and the camera goes back from 1.24 to 1, in 1.1 s.
    static func letGo(at t: Double) -> Double { Hello.ease(clamp(t / 1.1)) }
    /// The light screen comes in (`wh`).
    static func light(at t: Double) -> Double { FirstHello.smooth((t - 1.6) / (read - 0.6)) }
    /// The silk and the pen turn from added light to normal color (`SW`).
    static func blend(at t: Double) -> Double { FirstHello.smooth((light(at: t) - 0.2) / 0.6) }
    /// The bottom line's color turns from near-white to #1b1f24 (`tc`).
    static func tone(at t: Double) -> Double { FirstHello.smooth((light(at: t) - 0.42) / 0.16) }
    /// The silk's clock (`T`, seconds since the opening) slows to ~45 % after the writing.
    static func silkClock(_ clock: Double, t: Double) -> Double {
        let hx = max(0, t - read)
        return clock - 0.55 * hx * hx / (hx + 1)
    }
    /// The flow fades out in 1.0 s from the exit.
    static func fade(at now: Double, exitAt: Double?) -> Double {
        guard let exitAt else { return 1 }
        return 1 - FirstHello.smooth(now - exitAt)
    }
    /// The main menu (or the built error screen) fades in from 0.45 s after the exit, in 1.15 s.
    static func menu(at now: Double, exitAt: Double?) -> Double {
        guard let exitAt else { return 0 }
        return FirstHello.smooth((now - exitAt - 0.45) / 1.15)
    }

    /// The bottom line: its words and opacity. It fades in from 0.7 s. The words change to
    /// "You’re all set" at 6.1 s through a 0.36 s dip; when the library comes later, 0.18 s after
    /// it (the dip's first half could not be known). Never after a failed read.
    static func line(at now: Double, _ flow: FirstRunFlow) -> (words: String, opacity: Double) {
        guard let start = flow.startAt else { return ("Getting your music", 0) }
        let t = now - start
        var change: Double?
        if let allSet = flow.allSetAt {
            let normal = start + read + FirstRunFlow.setAfter
            change = allSet <= normal + 1e-9 ? normal : allSet + 0.18
        }
        var dip = 1.0
        if let change, now >= change - 0.18, now < change + 0.18 { dip = abs(now - change) / 0.18 }
        let words = change.map { now >= $0 } == true ? "You’re all set" : "Getting your music"
        return (words, clamp((t - 0.7) / 0.45) * dip * fade(at: now, exitAt: flow.exitAt))
    }

    // MARK: Drawing

    /// The hello colors' glow under a flying cover (the mock draws a radial gradient per cover):
    /// 7 sprites, one per color, made once.
    @MainActor static let glows: [CGImage] = {
        let side = 64, space = CGColorSpace(name: CGColorSpace.sRGB)!
        return ([0x8e5cc6, 0x2d8be0, 0x3fb6c9, 0x5cc24a, 0xf2c230, 0xf28a30, 0xe65c9c] as [UInt32]).compactMap { v in
            guard let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            let (r, g, b) = (CGFloat(v >> 16 & 255) / 255, CGFloat(v >> 8 & 255) / 255, CGFloat(v & 255) / 255)
            let colors = [CGColor(srgbRed: r, green: g, blue: b, alpha: 1), CGColor(srgbRed: r, green: g, blue: b, alpha: 0)] as CFArray
            guard let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) else { return nil }
            let mid = CGPoint(x: Double(side) / 2, y: Double(side) / 2), unit = Double(side) / 2.2  // the square is 2.2 x size
            c.drawRadialGradient(gradient, startCenter: mid, startRadius: 0.3 * unit, endCenter: mid, endRadius: 1.05 * unit,
                                 options: [.drawsBeforeStartLocation])
            return c.makeImage()
        }
    }()

    /// The pen's rainbow (`MG`), along the path from x 18 to 605.
    static let penGradient = Gradient(colors: FirstHello.colors)

    /// One cover (`cover()`): its glow, the cover, and a white flash, at (x, y) px, turned by
    /// `angle`, `size` px wide.
    static func drawCover(_ context: GraphicsContext, _ image: GraphicsContext.ResolvedImage, glows: [GraphicsContext.ResolvedImage],
                          x: Double, y: Double, angle: Double, size: Double, alpha: Double, flash: Double, glow: Double) {
        guard alpha > 0.001, size > 0 else { return }
        var c = context
        c.translateBy(x: x, y: y)
        c.rotate(by: .radians(angle))
        if glow > 0, !glows.isEmpty {
            let i = min(glows.count - 1, max(0, Int((clamp(x / 600) * 6).rounded())))
            var g = c
            g.blendMode = .plusLighter
            g.opacity = glow * alpha
            g.draw(glows[i], in: CGRect(x: -size * 1.1, y: -size * 1.1, width: size * 2.2, height: size * 2.2))
        }
        let square = CGRect(x: -size / 2, y: -size / 2, width: size, height: size)
        c.opacity = alpha
        c.draw(image, in: square)
        if flash > 0 {
            c.blendMode = .plusLighter
            c.opacity = alpha * flash
            c.fill(Path(square), with: .color(.white))
        }
    }

    /// The pen of light: a wide soft line, the rainbow line and a white core, added as light; on
    /// the light screen (`light`) the rainbow is drawn normally too (`penPath()`).
    static func drawPen(_ context: GraphicsContext, _ path: Path, opacity o: Double, light: Double) {
        guard o > 0 else { return }
        var c = context
        c.translateBy(x: origin.x, y: origin.y)
        c.scaleBy(x: scale, y: scale)
        let shading = GraphicsContext.Shading.linearGradient(penGradient, startPoint: CGPoint(x: 18, y: 0), endPoint: CGPoint(x: 605, y: 0))
        func stroke(_ width: Double, _ alpha: Double, _ style: GraphicsContext.Shading, _ mode: GraphicsContext.BlendMode) {
            guard alpha > 0 else { return }
            var s = c
            s.blendMode = mode
            s.opacity = alpha
            s.stroke(path, with: style, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
        stroke(37, 0.28 * o, shading, .plusLighter)
        stroke(13.4, 0.9 * o, shading, .plusLighter)
        stroke(4.1, 0.55 * o * (1 - light), .color(.white), .plusLighter)
        if light > 0 {
            stroke(26, 0.35 * o * light, shading, .normal)
            stroke(10.5, 0.8 * o * light, shading, .normal)
        }
    }

    /// The light screen (`#hlight`): linear-gradient(#f4f8fb, #d6e2ec).
    static func drawLight(_ context: inout GraphicsContext, size: CGSize, opacity: Double) {
        guard opacity > 0 else { return }
        var c = context
        c.opacity = opacity
        c.fill(Path(CGRect(origin: .zero, size: size)),
               with: .linearGradient(Gradient(colors: [Color(hex: 0xf4f8fb), Color(hex: 0xd6e2ec)]),
                                     startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
    }
}

/// Which cover each tile shows. A tile whose own cover has not come takes one that has, and keeps
/// its cover for good once drawn, so no cover changes in flight (CTO: draw a tile only once its
/// picture is in memory).
@MainActor final class FirstMusicPicks {
    private var picks: [Int: String] = [:]

    /// The cover for tile `key`: the one it took before while that one is still there, else its
    /// own (`wish`) when ready, else a ready one. Nil when no cover is ready.
    func pick(_ key: Int, wish: String, ready: [String]) -> String? {
        if let held = picks[key], ready.contains(held) { return held }
        guard !ready.isEmpty else { return nil }
        let take = ready.contains(wish) ? wish : ready[abs(key &* 7 &+ 3) % ready.count]
        picks[key] = take
        return take
    }

    /// The covers to look up: the flow's list, then the covers tiles already took that left the
    /// list (a later small read comes first and cuts the list at 60), so a drawn tile keeps its
    /// picture while the cover is in memory (Codex P2).
    func sources(_ covers: [String]) -> [String] {
        let listed = Set(covers)
        var out = covers, added = listed
        for key in picks.keys.sorted() {
            guard let id = picks[key], !added.contains(id) else { continue }
            added.insert(id)
            out.append(id)
        }
        return out
    }
}

/// Phases 4 to 6 over the whole screen: the dark screen with Hello letting go, the silk, the light
/// screen, the covers, the pen and the bottom line; after the exit all fades out over the main
/// menu (or the built error screen) that fades in on top (`FirstRunFadeIn`). With Reduce Motion:
/// "Music" stands written with its covers on the light screen, and Hello cross-fades to it.
struct FirstMusicView: View {
    let flow: FirstRunFlow
    /// The silk's clock goes on from the opening's (Hello's) start.
    let helloAt: Double
    @Environment(\.pocketMeasures.screenHeight) private var screenHeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval
    @Environment(\.artwork) private var artwork
    @Environment(\.firstRunFrames) private var report
    @State private var frames = FirstRunFrameRecorder()
    @State private var picks = FirstMusicPicks()
    @State private var over = false

    var body: some View {
        TimelineView(.animation(minimumInterval: effectInterval ?? 1.0 / 60, paused: fixedTime != nil || over)) { context in
            let now = fixedTime ?? context.date.timeIntervalSinceReferenceDate
            if let start = flow.startAt, now < (flow.doneAt ?? .infinity) {
                scene(now: now, t: max(0, now - start))
            } else {
                Color.clear.task { if fixedTime == nil { record(phase: nil) } }
            }
        }
        .frame(width: Pocket.screenWidth, height: screenHeight)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel(FirstMusic.line(at: Date().timeIntervalSinceReferenceDate, flow).words)
        .task(id: flow.doneAt) {
            guard fixedTime == nil, let done = flow.doneAt else { return }
            let wait = done - Date().timeIntervalSinceReferenceDate
            if wait > 0 { try? await Task.sleep(for: .seconds(wait + 0.05)) }
            if !Task.isCancelled { over = true }
        }
    }

    private func record(phase: String?) {
        guard fixedTime == nil, report != nil else { return }
        frames.frame(phase: phase, report: report)
    }

    private func phase(now: Double, t: Double) -> String? {
        if let exitAt = flow.exitAt, now >= exitAt { return "exit" }
        return t < FirstMusic.read ? "music" : "hold"
    }

    /// The person's covers that are in memory, in the flow's order, and the ones tiles already
    /// took.
    private func loadedCovers() -> (ready: [String], images: [String: CGImage]) {
        var ready: [String] = [], images: [String: CGImage] = [:]
        for id in picks.sources(flow.covers) {
            guard images[id] == nil, let image = artwork.image(for: id) else { continue }
            ready.append(id)
            images[id] = image
        }
        return (ready, images)
    }

    /// The cover for each tile (key = tile index) and each ambient cover (key 1000 + index). A
    /// cover is picked (and kept) only once its tile shows, so a tile that comes later can still
    /// take its own cover when that one arrives (Codex P2).
    private func pickCovers(_ ready: [String], t: Double, still: Bool) -> (tiles: [String?], ambient: [String?]) {
        let covers = flow.covers
        guard !covers.isEmpty else { return ([], []) }
        let tiles = FirstMusic.tiles.enumerated().map { i, tile -> String? in
            guard still || t >= min(FirstMusic.shows(tile), tile.arrive - FirstMusic.fly) else { return nil }  // on the silk, or already in flight
            return picks.pick(i, wish: covers[tile.cover % covers.count], ready: ready)
        }
        let ambient = FirstMusic.ambient.enumerated().map { i, a -> String? in
            guard !still, t >= a.born else { return nil }
            return picks.pick(1000 + i, wish: covers[a.cover % covers.count], ready: ready)
        }
        return (tiles, ambient)
    }

    private func scene(now: Double, t: Double) -> some View {
        let still = reduceMotion
        let live = fixedTime == nil
        if live { record(phase: phase(now: now, t: t)) }
        let fade = FirstMusic.fade(at: now, exitAt: flow.exitAt)
        let (ready, images) = loadedCovers()
        let (tileCovers, ambientCovers) = pickCovers(ready, t: t, still: still)
        let clock = max(0, now - helloAt)
        let letGo = still ? 1 : FirstMusic.letGo(at: t)
        let zoom = FirstHello.zoom + (1 - FirstHello.zoom) * CGFloat(letGo)
        let tone = still ? 1 : FirstMusic.tone(at: t)
        let line = FirstMusic.line(at: now, flow)
        let recorder = live && report != nil ? frames : nil
        return ZStack(alignment: .topLeading) {
            SwiftUI.Canvas { context, size in
                let started = CACurrentMediaTime()
                FirstHello.drawBackground(&context, size: size, glow: 1 - letGo)
                FirstMusic.drawLight(&context, size: size, opacity: still ? 1 : FirstMusic.light(at: t))
                let silkLight = still ? 1 : FirstMusic.blend(at: t)
                let silkOpacity = (still ? 1 : 1 + 0.25 * FirstHello.smooth(t / 1.1)) * fade
                // The mock draws the silk, the pen and the covers on one clear canvas over the
                // screens: its added light ('lighter') adds to that canvas only, so on the light
                // screen it stays colored and never washes out to white.
                context.drawLayer { layer in
                    FirstHello.drawSilk(&layer, clock: still ? 0 : FirstMusic.silkClock(clock, t: t), opacity: silkOpacity, light: silkLight)
                    drawFlow(&layer, t: still ? FirstMusic.read + 1 : t, clock: clock, fade: fade, still: still,
                             images: images, tiles: tileCovers, ambient: ambientCovers)
                }
                recorder?.draw(CACurrentMediaTime() - started)
            }
            // Hello lets go of its light (the camera goes back to 1 as it does).
            if letGo < 1 || still {
                FirstHelloWord(written: 1, glint: nil, from: still ? 0 : letGo)
                    .offset(x: FirstHello.wordOrigin(screenHeight: screenHeight).x, y: FirstHello.wordOrigin(screenHeight: screenHeight).y)
                    .frame(width: Pocket.screenWidth, height: screenHeight, alignment: .topLeading)
                    .scaleEffect(still ? FirstHello.zoom : zoom, anchor: .center)
                    .opacity(still ? 1 - FirstHello.smooth(t / 1.1) : 1)
                    .background {
                        if still {  // Reduce Motion: Hello's dark screen cross-fades away too
                            SwiftUI.Canvas { context, size in FirstHello.drawBackground(&context, size: size) }
                                .opacity(1 - FirstHello.smooth(t / 1.1))
                        }
                    }
            }
            bottomLine(line, tone: tone)
        }
        .frame(width: Pocket.screenWidth, height: screenHeight)
    }

    /// The bottom line, 12 points from the screen's bottom: Helvetica 11 bold, near-white with a
    /// soft dark shadow on the dark screen, #1b1f24 with a soft light halo on the light one.
    private func bottomLine(_ line: (words: String, opacity: Double), tone: Double) -> some View {
        func mix(_ ink: Double) -> Double { 1 + (ink / 255 - 1) * tone }  // white to #1b1f24
        let color = Color(red: mix(27), green: mix(31), blue: mix(36), opacity: 0.85 + 0.15 * tone)
        let dark = 0.9 * max(0, 1 - 2 * tone), halo = 0.95 * max(0, 2 * tone - 1)
        let haloColor = Color(red: 240 / 255, green: 245 / 255, blue: 250 / 255)
        return Text(line.words)
            .font(.helvetica(11, bold: true))
            .foregroundStyle(color)
            .shadow(color: Color(red: 5 / 255, green: 7 / 255, blue: 11 / 255).opacity(dark), radius: 4, y: 1)
            .shadow(color: haloColor.opacity(halo), radius: 3)
            .shadow(color: haloColor.opacity(halo), radius: 1)
            .lineLimit(1)
            .frame(height: 15)
            .padding(.horizontal, 18)
            .frame(width: Pocket.screenWidth, height: screenHeight - 12, alignment: .bottom)
            .opacity(line.opacity)
    }

    /// The ambient covers on the silk, the tiles riding and flying onto the pen line, and the pen.
    private func drawFlow(_ context: inout GraphicsContext, t: Double, clock: Double, fade: Double, still: Bool,
                          images: [String: CGImage], tiles: [String?], ambient: [String?]) {
        var resolved: [String: GraphicsContext.ResolvedImage] = [:]
        for (id, image) in images { resolved[id] = context.resolve(Image(decorative: image, scale: 1)) }
        let glows = FirstMusic.glows.map { context.resolve(Image(decorative: $0, scale: 1)) }
        // The pen (`pen()`), in path units: the part written, then the i dot at the end.
        let written = FirstMusic.written(at: t)
        let penOpacity = fade * (1 - 0.6 * FirstHello.smooth((t - FirstMusic.read - 0.3) / 1))
        let light = FirstMusic.blend(at: t)
        if written > 0 {
            let shape = FirstMusic.shape
            let share = min(1, written * shape.length / max(shape.mainLength, 1))
            FirstMusic.drawPen(context, share >= 1 ? shape.main : shape.main.trimmedPath(from: 0, to: share), opacity: penOpacity, light: light)
            let dot = FirstMusic.dot(at: t)
            if dot > 0 { FirstMusic.drawPen(context, shape.dot, opacity: penOpacity * dot, light: light) }
        }
        // The covers, in the mock's canvas pixels.
        var px = context
        px.scaleBy(x: 0.5, y: 0.5)
        let read = FirstMusic.read
        if !still {
            for (a, id) in zip(FirstMusic.ambient, ambient) {
                guard let id, let image = resolved[id] else { continue }
                let age = t - a.born
                guard age >= 0 else { continue }
                let x = a.x0 - (40 + 40 * a.z) * age
                guard x >= -40 else { continue }
                let y = FirstHello.ribbon(a.band, a.f, x: x, clock: clock)
                let y2 = FirstHello.ribbon(a.band, a.f, x: x + 6, clock: clock)
                let size = (14 + 22 * a.z) * (0.3 + 0.7 * FirstMusic.out3(age / 0.5))
                let alpha = 0.55 * FirstMusic.clamp(age / 0.3) * fade * (1 - FirstHello.smooth((t - read + 0.7) / 0.7))
                FirstMusic.drawCover(px, image, glows: glows, x: x, y: y, angle: atan2(y2 - y, 6) * 0.55, size: size, alpha: alpha,
                                     flash: age < 0.5 ? 0.8 * (1 - age / 0.5) : 0, glow: 0.22)
            }
        }
        for (tile, id) in zip(FirstMusic.tiles, tiles) {
            guard let id, let image = resolved[id] else { continue }
            drawTile(px, tile, image, glows: glows, t: t, clock: clock, fade: fade, still: still)
        }
    }

    /// One tile (`flow()`): it rides the silk in from the right, then flies on a curve to its
    /// place and lands with a short flash.
    private func drawTile(_ context: GraphicsContext, _ c: FirstMusic.Tile, _ image: GraphicsContext.ResolvedImage,
                          glows: [GraphicsContext.ResolvedImage], t: Double, clock: Double, fade: Double, still: Bool) {
        let size = FirstMusic.tileSize * 2
        if still {
            FirstMusic.drawCover(context, image, glows: [], x: c.x, y: c.y, angle: c.angle, size: size, alpha: fade, flash: 0, glow: 0)
            return
        }
        let td = c.arrive - FirstMusic.fly
        if t < td {
            let age = t - FirstMusic.shows(c)
            guard age >= 0 else { return }
            let x = c.xd + FirstMusic.ride * (td - t)
            let y = FirstHello.ribbon(c.lane, c.f, x: x, clock: clock)
            let y2 = FirstHello.ribbon(c.lane, c.f, x: x + 6, clock: clock)
            FirstMusic.drawCover(context, image, glows: glows, x: x, y: y, angle: atan2(y2 - y, 6) * 0.55,
                                 size: 20 * (0.3 + 0.7 * FirstMusic.out3(age / 0.5)), alpha: FirstMusic.clamp(age / 0.25) * fade,
                                 flash: age < 0.5 ? 0.8 * (1 - age / 0.5) : 0, glow: 0.24)
            return
        }
        let q = FirstMusic.out3((t - td) / FirstMusic.fly)
        let sx = c.xd, sy = FirstHello.ribbon(c.lane, c.f, x: sx, clock: clock)
        let sy2 = FirstHello.ribbon(c.lane, c.f, x: sx + 6, clock: clock)
        let a0 = atan2(sy2 - sy, 6) * 0.55
        let mx = (sx + c.x) / 2, my = min(sy, c.y) - 40 - 30 * c.r
        let m: Double = 1 - q
        let (k0, k1, k2): (Double, Double, Double) = (m * m, 2 * m * q, q * q)
        let x: Double = k0 * sx + k1 * mx + k2 * c.x
        let y: Double = k0 * sy + k1 * my + k2 * c.y
        let land = t - c.arrive
        let flash = land > -0.08 && land < 0.4 ? 0.7 * (1 - FirstMusic.clamp((land + 0.08) / 0.48)) : 0
        FirstMusic.drawCover(context, image, glows: glows, x: x, y: y, angle: a0 + (c.angle - a0) * q, size: 20 + (size - 20) * q,
                             alpha: fade, flash: flash, glow: 0.24 * (1 - q))
    }
}

/// The screen under the flow: hidden while the flow runs, then the main menu (or the built error
/// screen) fades in over the fading flow. One shape in every case, so the screen keeps its
/// identity (and its state) when the fade ends.
struct FirstRunFadeIn: ViewModifier {
    /// The flow, when it runs on this screen (the phone, not a preview).
    let flow: FirstRunFlow?
    @Environment(\.animationTime) private var fixedTime
    @State private var over = false

    func body(content: Content) -> some View {
        let on = flow != nil && !over
        TimelineView(.animation(paused: !on || fixedTime != nil || flow?.exited != true)) { context in
            let now = fixedTime ?? context.date.timeIntervalSinceReferenceDate
            let shown: Double = {
                guard on, let flow else { return 1 }
                guard flow.exited else { return 0 }
                return FirstMusic.menu(at: now, exitAt: flow.exitAt)
            }()
            content
                .opacity(shown)
                .allowsHitTesting(shown > 0.5)
                .task(id: on && shown >= 1) { if on, fixedTime == nil, shown >= 1 { over = true } }
        }
    }
}
