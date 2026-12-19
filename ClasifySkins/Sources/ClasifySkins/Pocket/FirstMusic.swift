import ClasifyCore
import QuartzCore
import SwiftUI

/// iPhone first run "Fade in", phases 4 to 6 (mock 26 `ym()`, `flow()`, `pen()`; Jason's build OK
/// 05:55 JST 12-18). First run v2 (mock chip 6 `OPT` D; Jason's build OK 12:58 JST 12-18; spec
/// first-run/v2/first-run-v2-build-spec.md): Jason's own handwriting, flat framed tiles on a rainbow
/// ribbon, the i dot a light, each album once. After Allow, Hello lets go of its light into the
/// silk; a pen of light writes "Music"; the person's covers ride the silk and fly onto the pen line
/// in writing order, the i dot last; the screen turns light. Then a calm hold, and the exit: all fades out and the main menu
/// fades in. Times `t` are seconds since Allow (`FirstRunFlow.startAt`). Positions of the covers
/// are the mock's canvas pixels (2 a unit), as `FirstHello.ribbon`.
enum FirstMusic {
    static let read = FirstRunFlow.read
    /// The covers on the silk start here (`W0`); a cover flies 0.75 s from the silk to its place
    /// (`FLY`) and rides the silk at 95 px a second (`RIDE`).
    static let w0 = 0.5, fly = 0.75, ride = 95.0
    /// "Music" at 0.37 of its path size (`SM`), placed by `MX`, `MY`; a tile 7.5 px wide (`MTS`)
    /// every 1.22 x 7.5 px of the scaled line (`GAP`). Under the tiles a rainbow ribbon 5.5 px wider
    /// than a tile (`RW`).
    static let scale = 0.37, tileSize = 7.5, tileStep = 1.22, ribbonWidth = 5.5
    static let origin = CGPoint(x: 150 - 311.5 * 0.37, y: 142 - 127 * 0.37)

    /// "Music" in Jason's own handwriting (`MUS`): a Catmull-Rom curve through 93 points traced from
    /// his photo (`music-handwriting-trace.py`, scale 0.47). The last part is his i dot (a dash).
    static let musicPath = "M24.8 57.7 C28.7 54.7 39.7 46.1 48.3 39.8 C56.9 33.5 68.3 24.8 76.5 20.1 C84.7 15.4 92.0 11.6 97.7 11.6 C103.3 11.6 108.5 14.0 110.3 20.1 C112.1 26.2 111.1 36.5 108.5 48.3 C105.8 60.0 99.7 76.9 94.4 90.6 C89.0 104.3 82.6 116.8 76.5 130.5 C70.4 144.2 63.3 159.1 57.7 172.8 C52.1 186.5 46.4 201.6 42.7 212.8 C38.9 224.0 35.1 240.0 35.1 240.0 C35.1 240.0 38.1 225.9 42.7 212.8 C47.2 199.6 56.0 176.3 62.4 161.1 C68.8 145.8 74.2 132.9 81.2 121.1 C88.3 109.4 95.3 101.5 104.7 90.6 C114.1 79.6 127.0 66.1 137.6 55.3 C148.2 44.5 160.5 32.1 168.2 25.7 C175.8 19.4 179.7 16.8 183.7 17.3 C187.7 17.7 191.5 21.0 192.1 28.5 C192.7 36.1 190.2 49.7 187.4 62.4 C184.6 75.1 179.6 91.4 175.2 104.7 C170.8 118.0 166.2 129.7 161.1 142.3 C156.0 154.8 150.0 168.3 144.7 179.9 C139.3 191.5 132.9 204.0 129.1 211.8 C125.4 219.7 122.1 226.9 122.1 226.9 C122.1 226.9 125.0 220.5 129.1 211.8 C133.3 203.2 141.3 187.6 147.0 175.2 C152.7 162.8 157.2 149.3 163.5 137.6 C169.7 125.8 177.2 114.9 184.6 104.7 C192.0 94.5 200.3 85.1 208.1 76.5 C215.9 67.9 223.8 60.7 231.6 53.0 C239.4 45.3 248.7 36.2 255.1 30.4 C261.5 24.6 266.1 19.0 270.1 18.2 C274.2 17.4 278.6 19.8 279.5 25.7 C280.5 31.7 279.4 42.9 275.8 53.9 C272.2 64.9 264.3 79.0 257.9 91.5 C251.5 104.0 243.2 116.7 237.2 129.1 C231.3 141.5 226.6 154.2 222.2 165.8 C217.8 177.4 213.3 190.2 210.9 198.7 C208.6 207.1 207.0 212.0 208.1 216.5 C209.2 221.1 213.6 225.9 217.5 225.9 C221.4 225.9 225.7 221.5 231.6 216.5 C237.5 211.6 244.9 205.6 252.8 196.3 C260.6 187.1 271.8 171.8 278.6 161.1 C285.4 150.3 293.0 132.7 293.6 131.9 C294.3 131.2 286.3 148.0 282.4 156.4 C278.4 164.8 272.5 175.2 270.1 182.2 C267.8 189.3 266.8 194.4 268.3 198.7 C269.7 203.0 274.9 207.3 278.6 208.1 C282.3 208.9 285.5 208.1 290.4 203.4 C295.2 198.7 301.9 188.3 307.7 179.9 C313.6 171.4 320.9 159.3 325.6 152.6 C330.3 146.0 335.5 137.7 335.9 139.9 C336.4 142.1 331.1 156.8 328.4 165.8 C325.8 174.8 321.1 185.4 320.0 194.0 C318.9 202.6 319.3 211.6 321.8 217.5 C324.3 223.3 330.6 227.8 335.0 229.2 C339.4 230.6 342.5 230.2 348.2 225.9 C353.8 221.6 361.6 211.8 368.8 203.4 C376.0 194.9 385.4 185.0 391.4 175.2 C397.4 165.4 401.0 152.8 404.6 144.6 C408.1 136.5 413.2 127.5 412.6 126.3 C411.9 125.1 405.1 133.0 400.8 137.6 C396.5 142.2 387.6 149.5 386.7 154.0 C385.8 158.6 390.9 162.4 395.2 164.8 C399.5 167.3 405.2 166.6 412.6 168.6 C419.9 170.6 433.7 173.0 439.3 177.1 C445.0 181.1 448.5 187.2 446.4 193.0 C444.3 198.8 433.9 205.4 426.6 211.8 C419.4 218.3 409.7 228.6 403.1 231.6 C396.6 234.6 388.0 231.4 387.6 229.7 C387.2 228.0 395.5 225.6 400.8 221.2 C406.1 216.8 411.4 211.1 419.6 203.4 C427.8 195.7 440.8 184.7 450.1 175.2 C459.5 165.6 470.1 152.3 476.0 146.0 C481.9 139.8 484.9 135.1 485.4 137.6 C485.9 140.1 481.8 152.5 478.8 161.1 C475.8 169.7 470.2 181.3 467.5 189.3 C464.9 197.3 462.2 203.1 462.8 209.0 C463.5 214.9 467.7 221.7 471.3 224.5 C474.9 227.3 479.0 229.3 484.5 225.9 C489.9 222.6 497.1 212.8 504.2 204.3 C511.2 195.9 520.1 183.6 526.8 175.2 C533.4 166.8 539.1 157.2 544.1 154.0 C549.2 150.9 556.1 157.7 556.8 156.4 C557.6 155.0 552.0 147.2 548.9 146.0 C545.7 144.9 541.6 145.9 538.0 149.3 C534.5 152.8 530.2 158.5 527.7 166.7 C525.2 174.9 522.2 189.4 523.0 198.7 C523.8 207.9 527.7 216.7 532.4 222.2 C537.1 227.7 543.8 230.6 551.2 231.6 C558.6 232.5 569.2 230.9 577.0 227.8 C584.9 224.7 594.7 215.3 598.2 212.8 M494.8 87.3 L496.8 86.3"
    /// The i dot's dash (`MPD`) starts here; a tile at it would be a dot tile (none: the dot is a light).
    static let dotAt = CGPoint(x: 495.8, y: 86.8)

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

    /// One tile place on the pen line: `u` its share of the path, `x`, `y` (px), when it lands
    /// (`arrive`), where it leaves the silk (`xd`), its silk band (`lane`, `f`). Tiles lie flat.
    struct Tile {
        var u: Double, x: Double, y: Double
        var r: Double, lane: Int, f: Double
        var arrive = 0.0, xd = 0.0
    }

    /// The tile places (`MSL` without its i dot tile, which never shows): one every 1.22 tiles
    /// along the line, but none closer than 2 x 7.5 x 0.82 px to an earlier one, so the stems
    /// the hand retraces get no second tile. `FirstRunFlow.tilePlaces` of them.
    static let tiles: [Tile] = {
        let total = shape.length
        let n = Int(total * scale / (tileSize * tileStep))
        var rnd = Seeded(s: 5), out: [(tile: Tile, dot: Bool)] = []
        for i in 0..<n {
            let u = (Double(i) + 0.5) / Double(n)
            let a = shape.point(at: total * u)
            let x = 2 * (Double(origin.x) + Double(a.x) * scale), y = 2 * (Double(origin.y) + Double(a.y) * scale)
            if out.contains(where: { hypot($0.tile.x - x, $0.tile.y - y) < 2 * tileSize * 0.82 }) { continue }
            let dot = abs(Double(a.x) - Double(dotAt.x)) < 5 && Double(a.y) < 95.3
            let r = rnd.next(), lane = rnd.next() < 0.5 ? 0 : 1, f = 0.2 + 0.6 * rnd.next()
            out.append((Tile(u: u, x: x, y: y, r: r, lane: lane, f: f), dot))
        }
        return out.filter { !$0.dot }.map { place in
            var tile = place.tile
            tile.arrive = 1.6 + tile.u * (read - 2.6) + (tile.r - 0.5) * 0.1
            tile.xd = min(600, tile.x + 70 + 60 * tile.r)
            return tile
        }
    }()

    /// A cover that rides the silk across the screen and is gone by ~3.4 s.
    struct Ambient {
        var born: Double, band: Int, f: Double, x0: Double, z: Double
    }

    static let ambient: [Ambient] = {
        var rnd = Seeded(s: 9)
        return (0..<FirstRunFlow.riders).map { i in
            let born = w0 + Double(i) * (read - 3.2) / Double(FirstRunFlow.riders)
            let band = rnd.next() < 0.5 ? 0 : 1, f = rnd.next() < 0.5 ? 0.15 : 0.85
            let x0 = 560 + 80 * rnd.next(), z = 0.25 + 0.3 * rnd.next()
            return Ambient(born: born, band: band, f: f, x0: x0, z: z)
        }
    }()

    // MARK: Times

    /// When a tile first shows: it comes in on the silk (`born` in `flow()`), at most 1.2 s
    /// before it leaves the silk.
    static func shows(_ c: Tile) -> Double {
        let td = c.arrive - fly, ts = td - (600 - c.xd) / ride
        return max(ts, w0 + 0.1 + c.r * 0.6, td - 1.2)
    }

    static func clamp(_ x: Double) -> Double { min(max(x, 0), 1) }
    static func out3(_ x: Double) -> Double { 1 - pow(1 - clamp(x), 3) }

    /// How much of "Music" is written (`pen()`): the hello hand, from 1.15 s for `read` - 2.6 s.
    static func written(at t: Double) -> Double { FirstHello.hand(clamp((t - 1.15) / (read - 2.6))) }
    /// The i dot comes in as the pen ends.
    static func dot(at t: Double) -> Double { FirstHello.smooth((written(at: t) - 0.965) / 0.035) }
    /// Hello lets go of its light and the camera goes back from 1.24 to 1, in 1.1 s.
    static func letGo(at t: Double) -> Double { Hello.ease(clamp(t / 1.1)) }

    /// Hello's own time (`FirstHelloView`'s `t`) at Allow, when Music takes over: since Hello
    /// started, less the opening when this Hello opened with it.
    static func helloTime(_ flow: FirstRunFlow, helloAt: Double) -> Double {
        let opens = flow.openingAt.map { $0 == helloAt } == true
        return max(0, (flow.startAt ?? helloAt) - helloAt - (opens ? FirstHello.opening : 0))
    }

    /// The word's camera while Hello lets go: it starts from Hello's camera at Allow (so a press
    /// before Hello's camera came to rest does not make the word jump; CTO, Codex P2 on #1019)
    /// and goes back to rest (scale 1, no offset). Anchor: the screen's top left.
    static func letGoCamera(_ letGo: Double, helloTime: Double, screenHeight: CGFloat) -> (scale: CGFloat, offset: CGSize) {
        let from = FirstHello.camera(at: helloTime, screenHeight: screenHeight), k = CGFloat(letGo)
        return (from.scale + (1 - from.scale) * k, CGSize(width: from.offset.width * (1 - k), height: from.offset.height * (1 - k)))
    }
    /// The light screen comes in (`wh`): a doubled smoothstep.
    static func light(at t: Double) -> Double { FirstHello.smooth(FirstHello.smooth((t - 1.8) / (read - 1.2))) }
    /// The silk and the pen turn from added light to normal color (`SW`).
    static func blend(at t: Double) -> Double { FirstHello.smooth((light(at: t) - 0.2) / 0.6) }
    /// The bottom line's turn (`tc`): its color snaps from white to #1b1f24 at 0.5, in the middle
    /// of the dark-to-light turn, so it never blends into the screen.
    static func tone(at t: Double) -> Double { FirstHello.smooth((light(at: t) - 0.47) / 0.06) }
    /// The silk covers fade out from 2.5 s and are gone by 3.4 s.
    static func ridersFade(at t: Double) -> Double { 1 - FirstHello.smooth((t - 2.5) / 0.9) }
    /// The silk's clock (`T`, seconds since the opening) slows to ~45 % from 0.3 s before "You’re
    /// all set" (`setAt`, s since Allow; covers flow: `hx` from `SET - .3`).
    static func silkClock(_ clock: Double, t: Double, setAt: Double) -> Double {
        let hx = max(0, t - setAt + 0.3)
        return clock - 0.55 * hx * hx / (hx + 1)
    }
    /// Covers flow (Jason 12-19, fade-out in order): the covers, the silk and the bottom line
    /// fade out in 0.6 s from the exit (`DOORS`).
    static func fade(at now: Double, exitAt: Double?) -> Double {
        guard let exitAt else { return 1 }
        return 1 - FirstHello.smooth((now - exitAt) / 0.6)
    }
    /// The word (the pen) stays full until it fades out from 0.2 s after the exit, in 1.0 s.
    static func wordFade(at now: Double, exitAt: Double?) -> Double {
        guard let exitAt else { return 1 }
        return 1 - FirstHello.smooth((now - exitAt - 0.2) / 1.0)
    }
    /// The main menu (or the built error screen) fades in from 1.0 s after the exit, in 1.15 s,
    /// when the word is nearly gone (`FirstRunFlow.exit` = 2.15).
    static func menu(at now: Double, exitAt: Double?) -> Double {
        guard let exitAt else { return 0 }
        return FirstHello.smooth((now - exitAt - 1.0) / 1.15)
    }

    /// The bottom line: its words and opacity. It fades in from 0.7 s. The words change to
    /// "You’re all set" at `allSetAt` through a 0.36 s dip around it (mock chip 10 `sw2`). When
    /// ready came after `setMin` (and before the cap), 0.18 s after it: the dip's first half could
    /// not be known. Never after a failed read.
    static func line(at now: Double, _ flow: FirstRunFlow) -> (words: String, opacity: Double) {
        guard let start = flow.startAt else { return ("Getting your music", 0) }
        let t = now - start
        let late = !flow.capped && flow.readyAt.map { $0 > start + FirstRunFlow.setMin + 1e-9 } == true
        let change = flow.allSetAt.map { late ? $0 + 0.18 : $0 }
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
        if size < 20 {  // a small cover gets a white frame, 1.2 px each side (`OPT` D)
            c.fill(Path(square.insetBy(dx: -1.2, dy: -1.2)), with: .color(.white.opacity(0.95)))
        }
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

    /// Under the tiles (`under()`): two strokes in the screen's color hide the silk along the
    /// written line, then the rainbow ribbon, 5.5 px wider than a tile; the i dot is a round light
    /// of the ribbon (no tile). Widths are px (2 a point), drawn in path units.
    static func drawUnder(_ context: GraphicsContext, _ path: Path, dot: Double, fade: Double, light: Double, blend: Double) {
        guard fade > 0 else { return }
        var c = context
        c.translateBy(x: origin.x, y: origin.y)
        c.scaleBy(x: scale, y: scale)
        let k = 1 / (2 * scale), tile = tileSize * 2
        let screen = Color(red: (14 + 224 * light) / 255, green: (19 + 224 * light) / 255, blue: (28 + 220 * light) / 255)
        let rainbow = GraphicsContext.Shading.linearGradient(penGradient, startPoint: CGPoint(x: 18, y: 0), endPoint: CGPoint(x: 605, y: 0))
        func stroke(_ p: Path, _ width: Double, _ style: GraphicsContext.Shading, _ alpha: Double) {
            guard alpha > 0 else { return }
            var s = c
            s.opacity = alpha * fade
            s.stroke(p, with: style, style: StrokeStyle(lineWidth: width * k, lineCap: .round, lineJoin: .round))
        }
        stroke(path, tile + 20, .color(screen), 0.35)
        stroke(path, tile + 10, .color(screen), 0.7)
        stroke(path, tile + ribbonWidth, rainbow, 0.35 + 0.65 * blend)
        if dot > 0 { stroke(shape.dot, tile * 0.9, rainbow, dot) }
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

/// Which cover each tile place and each silk rider shows (`FirstRunPicks`): each album at most
/// once on the screen, a cover kept for good once drawn (CTO: draw a tile only once its picture is
/// in memory, no swap in flight). Also counts the loaded covers for the play log line.
@MainActor final class FirstMusicPicks {
    private(set) var picks = FirstRunPicks()
    /// The loaded covers at the pen start, of the covers known then; the line went out.
    var atPen: Int?, atPenOf = 0, logged = false

    func places(albums: Int) -> [Bool] { picks.places(albums: albums, places: FirstMusic.tiles.count) }
    func tile(_ place: Int, ready: [String]) -> String? { picks.tile(place, ready: ready) }
    /// Tile place `place` is drawn at `t` (log only: rode in or popped late).
    func drawn(_ place: Int, at t: Double, entry: Double) { picks.drawn(place, at: t, entry: entry) }
    var rodeIn: Int { picks.rodeIn }
    var poppedLate: Int { picks.poppedLate }
    func rider(_ i: Int, ready: [String], covers: [String], tiles: Int) -> String? {
        picks.rider(i, ready: ready, covers: covers, tiles: tiles)
    }

    /// The covers to look up: the flow's list, then the covers already taken that left the list
    /// (a later small read comes first and cuts the list), so a drawn tile keeps its picture while
    /// the cover is in memory (Codex P2).
    func sources(_ covers: [String]) -> [String] {
        let listed = Set(covers)
        var out = covers, added = listed
        for key in picks.picks.keys.sorted() {
            guard let id = picks.picks[key], !added.contains(id) else { continue }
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
    @Environment(\.firstRunCoverLog) private var coverLog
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

    /// `date`: the timeline's frame date. Move-120: the body runs several times in one frame
    /// (the exit builds the menu, covers load), and only a new date is a new frame.
    private func record(phase: String?, date: Double? = nil) {
        guard fixedTime == nil, report != nil else { return }
        frames.frame(phase: phase, date: date, report: report)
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

    /// The cover for each tile place and each silk rider. The places on are min(albums, places),
    /// spread evenly, fixed the first time albums are known; a cover is picked (and kept) only once its tile shows, so a tile that comes
    /// later can still take a cover that arrives later (Codex P2). Riders take only the albums past
    /// the tile albums.
    private func pickCovers(_ ready: [String], t: Double, still: Bool) -> (tiles: [String?], ambient: [String?]) {
        let covers = flow.covers
        guard !covers.isEmpty else { return ([], []) }
        let on = picks.places(albums: flow.placeAlbums)  // fixed once set: later albums go to the riders
        let tileCount = on.filter { $0 }.count
        let tiles = FirstMusic.tiles.enumerated().map { i, tile -> String? in
            let entry = min(FirstMusic.shows(tile), tile.arrive - FirstMusic.fly)
            guard on[i], still || t >= entry else { return nil }  // on the silk, or in flight
            let cover = picks.tile(i, ready: ready)
            if cover != nil, !still, fixedTime == nil { picks.drawn(i, at: t, entry: entry) }  // log only
            return cover
        }
        let ambient = FirstMusic.ambient.enumerated().map { i, a -> String? in
            guard !still, t >= a.born, FirstMusic.ridersFade(at: t) > 0 else { return nil }
            return picks.rider(i, ready: ready, covers: covers, tiles: tileCount)
        }
        return (tiles, ambient)
    }

    /// The play log line (counts and times only): the loaded covers at the pen start (1.15 s) and
    /// at the end of the writing, sent once at the end.
    private func countCovers(_ ready: [String], t: Double) {
        guard fixedTime == nil, let coverLog, !picks.logged else { return }
        let listed = Set(flow.covers)
        let loaded = ready.filter { listed.contains($0) }.count
        if picks.atPen == nil, t >= 1.15 { picks.atPen = loaded; picks.atPenOf = listed.count }
        guard t >= FirstMusic.read else { return }
        picks.logged = true
        var knownMs: Int?
        if let came = flow.coversAt, let start = flow.startAt { knownMs = Int((max(0, came - start) * 1000).rounded()) }
        coverLog(FirstRunPicks.logLine(albums: flow.covers.count, knownMs: knownMs, atPen: picks.atPen ?? loaded,
                                       atPenOf: picks.atPen == nil ? listed.count : picks.atPenOf, atEnd: loaded))
        let on = picks.places(albums: flow.placeAlbums).filter { $0 }.count
        func ms(_ at: Double?) -> Int? {
            guard let at, let start = flow.startAt else { return nil }
            return Int((max(0, at - start) * 1000).rounded())
        }
        coverLog(FirstRunPicks.tilesLine(places: FirstMusic.tiles.count, on: on, rodeIn: picks.rodeIn, popped: picks.poppedLate,
                                         firstMs: ms(flow.libraryAt), allMs: ms(flow.allAt), allFailed: flow.allFailed))
    }

    private func scene(now: Double, t: Double) -> some View {
        let still = reduceMotion
        let live = fixedTime == nil
        if live { record(phase: phase(now: now, t: t), date: now) }
        let fade = FirstMusic.fade(at: now, exitAt: flow.exitAt)
        let (ready, images) = loadedCovers()
        let (tileCovers, ambientCovers) = pickCovers(ready, t: t, still: still)
        countCovers(ready, t: t)
        let clock = max(0, now - helloAt)
        let letGo = still ? 1 : FirstMusic.letGo(at: t)
        let camera = FirstMusic.letGoCamera(letGo, helloTime: FirstMusic.helloTime(flow, helloAt: helloAt), screenHeight: screenHeight)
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
                    let setAt = (flow.allSetAt ?? flow.exitAt ?? now) - (flow.startAt ?? now)
                    FirstHello.drawSilk(&layer, clock: still ? 0 : FirstMusic.silkClock(clock, t: t, setAt: setAt), opacity: silkOpacity, light: silkLight)
                    drawFlow(&layer, t: still ? FirstMusic.read + 1 : t, clock: clock, fade: fade,
                             wordFade: FirstMusic.wordFade(at: now, exitAt: flow.exitAt), still: still,
                             images: images, tiles: tileCovers, ambient: ambientCovers)
                }
                recorder?.draw(CACurrentMediaTime() - started)
            }
            // Hello lets go of its light (the camera goes back to 1 as it does).
            if letGo < 1 || still {
                FirstHelloWord(written: 1, glint: nil, from: still ? 0 : letGo)
                    .offset(x: FirstHello.wordOrigin(screenHeight: screenHeight).x, y: FirstHello.wordOrigin(screenHeight: screenHeight).y)
                    .frame(width: Pocket.screenWidth, height: screenHeight, alignment: .topLeading)
                    .scaleEffect(still ? FirstHello.zoom : camera.scale, anchor: still ? .center : .topLeading)
                    .offset(still ? .zero : camera.offset)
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

    /// The bottom line, 12 points from the screen's bottom: Helvetica 11 bold. Its color snaps at
    /// the middle of the turn (`tc` 0.5): white (0.85) with a dark shadow on the dark screen,
    /// #1b1f24 with a light halo on the light one. A shadow or halo is on in every frame.
    private func bottomLine(_ line: (words: String, opacity: Double), tone: Double) -> some View {
        let dark = tone >= 0.5
        let color = dark ? Color(red: 27 / 255, green: 31 / 255, blue: 36 / 255) : Color.white.opacity(0.85)
        let shade = Color(red: 5 / 255, green: 7 / 255, blue: 11 / 255)
        let halo = Color(red: 240 / 255, green: 245 / 255, blue: 250 / 255).opacity(0.95 * max(0.75, FirstHello.smooth((tone - 0.5) * 2)))
        // CSS `0 0 2px, 0 1px 8px` (dark) and `0 0 6px, 0 0 2px` (light): a SwiftUI radius is half a CSS blur.
        return Text(line.words)
            .font(.helvetica(11, bold: true))
            .foregroundStyle(color)
            .shadow(color: dark ? halo : shade.opacity(0.9), radius: dark ? 3 : 1)
            .shadow(color: dark ? halo : shade.opacity(0.95), radius: dark ? 1 : 4, y: dark ? 0 : 1)
            .lineLimit(1)
            .frame(height: 15)
            .padding(.horizontal, 18)
            .frame(width: Pocket.screenWidth, height: screenHeight - 12, alignment: .bottom)
            .opacity(line.opacity)
    }

    /// The ambient covers on the silk, the tiles riding and flying onto the pen line, and the pen.
    private func drawFlow(_ context: inout GraphicsContext, t: Double, clock: Double, fade: Double, wordFade: Double, still: Bool,
                          images: [String: CGImage], tiles: [String?], ambient: [String?]) {
        var resolved: [String: GraphicsContext.ResolvedImage] = [:]
        for (id, image) in images { resolved[id] = context.resolve(Image(decorative: image, scale: 1)) }
        let glows = FirstMusic.glows.map { context.resolve(Image(decorative: $0, scale: 1)) }
        // The pen (`pen()`), in path units: the part written, then the i dot at the end.
        let written = FirstMusic.written(at: t)
        let penOpacity = wordFade  // covers flow: no dim after "You’re all set"; full until its one fade
        let light = FirstMusic.blend(at: t)
        if written > 0 {
            let shape = FirstMusic.shape
            let share = min(1, written * shape.length / max(shape.mainLength, 1))
            let line = share >= 1 ? shape.main : shape.main.trimmedPath(from: 0, to: share)
            let dot = FirstMusic.dot(at: t)
            FirstMusic.drawUnder(context, line, dot: dot, fade: fade, light: still ? 1 : FirstMusic.light(at: t), blend: light)
            FirstMusic.drawPen(context, line, opacity: penOpacity, light: light)
            if dot > 0 { FirstMusic.drawPen(context, shape.dot, opacity: penOpacity * dot, light: light) }
        }
        // The covers, in the mock's canvas pixels.
        var px = context
        px.scaleBy(x: 0.5, y: 0.5)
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
                let alpha = 0.55 * FirstMusic.clamp(age / 0.3) * fade * FirstMusic.ridersFade(at: t)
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
    /// place, turning flat, and lands with a short flash.
    private func drawTile(_ context: GraphicsContext, _ c: FirstMusic.Tile, _ image: GraphicsContext.ResolvedImage,
                          glows: [GraphicsContext.ResolvedImage], t: Double, clock: Double, fade: Double, still: Bool) {
        let size = FirstMusic.tileSize * 2
        if still {
            FirstMusic.drawCover(context, image, glows: [], x: c.x, y: c.y, angle: 0, size: size, alpha: fade, flash: 0, glow: 0)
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
        FirstMusic.drawCover(context, image, glows: glows, x: x, y: y, angle: a0 * (1 - q), size: 20 + (size - 20) * q,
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

extension EnvironmentValues {
    /// First run v2: one play log line at the end of the writing, with the albums read and the
    /// covers loaded (counts and times only). The phone sets it; nil elsewhere.
    @Entry public var firstRunCoverLog: (@MainActor @Sendable (String) -> Void)? = nil
    /// First run 120 (log only): a named moment of the first run, e.g. "menu built" (the main
    /// menu under the flow is first built, at the exit). The phone keeps its time; nil elsewhere.
    @Entry public var firstRunMark: (@MainActor @Sendable (String) -> Void)? = nil
}
