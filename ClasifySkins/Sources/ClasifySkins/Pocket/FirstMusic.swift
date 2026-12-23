import ClasifyCore
import QuartzCore
import SwiftUI

/// iPhone first run "Fade in", phases 4 to 6 (mock 26 `ym()`, `pen()`; Jason's build OK 05:55 JST
/// 12-18). Covers flow (mock chip 10 `flow()`, `halo()`; Jason's build OK 12:26 JST 12-19; spec
/// first-run/covers-flow/covers-flow-build-spec.md): after Allow, Hello lets go of its light into
/// the silk; a pen of light writes "Music" in Jason's own handwriting; the person's covers flow
/// right to left along the two silk waves, behind the word, each album once on the screen; the
/// screen turns light. "You’re all set" when the app is ready, then the exit in order: the covers
/// and the silk, then the word, fade out and the main menu fades in. Times `t` are seconds since
/// Allow (`FirstRunFlow.startAt`). Positions of the covers
/// are the mock's canvas pixels (2 a unit), as `FirstHello.ribbon`.
enum FirstMusic {
    static let read = FirstRunFlow.read
    /// "Music" at 0.37 of its path size (`SM`), placed by `MX`, `MY`.
    static let scale = 0.37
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

    // MARK: Times

    static func clamp(_ x: Double) -> Double { min(max(x, 0), 1) }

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

    /// How much of Hello's word shows at `t` after Allow (#1176): the pen goes on at Hello's own
    /// speed from where it was at Allow (`helloTime`), so an Allow while Hello still writes never
    /// shows more of the word than the pen has written. After the writing (2.5 s) this is 1, as
    /// before. The let-go (`letGo`) runs behind it from the word's start.
    static func helloWritten(at t: Double, helloTime: Double) -> Double {
        FirstHello.written(at: helloTime + max(0, t))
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
    /// #1203: how much of the silk is drawn in the flow's clear layer (the rest is drawn on the
    /// screen, as Hello draws it). It follows the light screen: 0 until 1.8 s, 1 from 6.4 s.
    static func silkInLayer(at t: Double) -> Double { light(at: t) }
    /// The silk and the pen turn from added light to normal color (`SW`).
    static func blend(at t: Double) -> Double { FirstHello.smooth((light(at: t) - 0.2) / 0.6) }
    /// The bottom line's turn (`tc`): its color snaps from white to #1b1f24 at 0.5, in the middle
    /// of the dark-to-light turn, so it never blends into the screen.
    static func tone(at t: Double) -> Double { FirstHello.smooth((light(at: t) - 0.47) / 0.06) }
    /// A flowing cover fades in over 0.5 s from its slot's `fadeInAt`.
    static func fadeIn(_ slot: FirstRunPicks.Slot, at t: Double) -> Double { clamp((t - slot.fadeInAt) / 0.5) }
    /// A flowing cover's height and tilt at `x` on its silk wave, at the silk's own (slowed)
    /// clock `waves`, so it stays on the line it rides through the hold and the exit.
    static func onWave(_ slot: FirstRunPicks.Slot, x: Double, waves: Double) -> (y: Double, angle: Double) {
        let y = FirstHello.ribbon(slot.lane, slot.across, x: x, clock: waves)
        let y2 = FirstHello.ribbon(slot.lane, slot.across, x: x + 6, clock: waves)
        return (y, atan2(y2 - y, 6) * 0.55)
    }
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
    /// Set 139 fault 1: the flow looks up its covers until they have faded out (`fade` at 0, the
    /// exit + 0.6 s). After that it draws none, so it asks for none.
    static func asksCovers(at now: Double, exitAt: Double?) -> Bool {
        fade(at: now, exitAt: exitAt) > 0
    }
    /// The word (the pen) stays full until it fades out from 0.2 s after the exit, in 1.0 s.
    static func wordFade(at now: Double, exitAt: Double?) -> Double {
        guard let exitAt else { return 1 }
        return 1 - FirstHello.smooth((now - exitAt - 0.2) / 1.0)
    }
    /// The flow draws its scene from Allow until `doneAt` (the exit's end), while its timeline runs.
    /// Issue #1161: once `over` (the timeline paused after doneAt), nothing. A paused timeline keeps
    /// its last frame date, which was before doneAt when no frame came in the 50 ms before `over`.
    static func drawsScene(now: Double, flow: FirstRunFlow, over: Bool) -> Bool {
        !over && flow.startAt != nil && now < (flow.doneAt ?? .infinity)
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

    /// A glossy card's soft shadow (chip 11 `card()`: `shadowBlur` 5 + 9 z canvas pixels, 2 to a
    /// unit), made once per slot at its size before it grows: the blurred rounded square in the
    /// shadow color (16, 26, 46), drawn with the shadow's alpha. No blur runs per frame (glow rules).
    /// `pad`: units of blur round the square.
    @MainActor static let shadows: [(image: CGImage, pad: Double)?] = FirstRunPicks.slots.map { shadowSprite(z: $0.z, size: $0.size) }

    static func shadowSprite(z: Double, size: Double) -> (image: CGImage, pad: Double)? {
        let k = 4.0  // bitmap pixels a unit
        let blur = (5 + 9 * z) / 2  // in units (the mock's canvas has 2 pixels a unit)
        let pad = 1.5 * blur + 1  // 3 sigma (sigma = blur / 2)
        let side = Int(((size + 2 * pad) * k).rounded(.up)), space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // The square is drawn one bitmap to the left; its shadow, moved one bitmap right, lands inside.
        let away = CGFloat(side)
        c.setShadow(offset: CGSize(width: away, height: 0), blur: blur * k,
                    color: CGColor(srgbRed: 16 / 255, green: 26 / 255, blue: 46 / 255, alpha: 1))
        let square = CGRect(x: pad * k - away, y: pad * k, width: size * k, height: size * k)
        c.addPath(CGPath(roundedRect: square, cornerWidth: 0.09 * size * k, cornerHeight: 0.09 * size * k, transform: nil))
        c.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        c.fillPath()
        return c.makeImage().map { ($0, pad) }
    }

    /// A glossy card's look at `t` (chip 11 `flow()`): its size (it grows as it comes forward to
    /// the left), its alpha (soft at the screen edges, no glow behind), its 3D turn with the wave
    /// (`yaw`, radians) and where the sheen is across it (it sweeps once near the middle).
    static func cardLook(_ slot: FirstRunPicks.Slot, index k: Int, t: Double, x: Double, angle: Double)
        -> (size: Double, alpha: Double, yaw: Double, sheen: Double) {
        let grow = 0.82 + 0.3 * (1 - x / 600)
        let edge = FirstHello.smooth(x / 80) * FirstHello.smooth((600 - x) / 80)
        let yaw = min(1, max(-1, angle * 2.4 + 0.28 * sin(0.9 * t + 1.7 * Double(k))))
        return (slot.size * grow, (0.9 + 0.1 * slot.z) * fadeIn(slot, at: t) * edge, yaw, (x - 330 + 60 * slot.z) / 170)
    }

    static let cardBase = Color(red: 0x20 / 255, green: 0x24 / 255, blue: 0x2b / 255)
    static func shade(_ alpha: Double) -> Color { Color(red: 8 / 255, green: 12 / 255, blue: 20 / 255).opacity(alpha) }
    static let sheenGradient = Gradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0.26), location: 0.5),
                                                .init(color: .white.opacity(0), location: 1)])

    /// One glossy card (chip 11 `card()`), in canvas units: at (x, y), turned by `angle`, then
    /// turned in 3D by `yaw` (drawn flat: x times cos, y sheared by 0.16 sin), `size` wide with
    /// corners of 0.09 size. Under it its soft shadow, then the base color, the cover in its true
    /// colors, the far side a little darker, the sheen (added light) and a white edge line.
    static func drawCard(_ context: GraphicsContext, _ image: GraphicsContext.ResolvedImage,
                         shadow: (image: GraphicsContext.ResolvedImage, pad: Double, base: Double)?,
                         x: Double, y: Double, angle: Double, size: Double, alpha: Double, yaw: Double, sheen: Double,
                         z: Double, light: Double) {
        guard alpha > 0.001, size > 0 else { return }
        let h = size / 2, box = CGRect(x: -h, y: -h, width: size, height: size), radius = 0.09 * size
        let turn = CGAffineTransform(a: cos(yaw), b: 0.16 * sin(yaw), c: 0, d: 1, tx: 0, ty: 0)
        if let shadow {  // the canvas shadow's offset is on the screen, 1 + 1.5 z units down
            var s = context
            s.translateBy(x: x, y: y + 1 + 1.5 * z)
            s.rotate(by: .radians(angle))
            s.concatenate(turn)
            s.opacity = alpha * (0.16 + 0.2 * z + 0.12 * (1 - light))
            let pad = shadow.pad * size / shadow.base
            s.draw(shadow.image, in: box.insetBy(dx: -pad, dy: -pad))
        }
        var c = context
        c.translateBy(x: x, y: y)
        c.rotate(by: .radians(angle))
        c.concatenate(turn)
        c.opacity = alpha
        let card = Path(roundedRect: box, cornerRadius: radius, style: .circular)
        c.fill(card, with: .color(cardBase))
        var inner = c
        inner.clip(to: card)
        inner.draw(image, in: box)
        let dark = abs(sin(yaw)) * 0.28
        if dark > 0 {  // the side turned away
            inner.fill(Path(box), with: .linearGradient(Gradient(colors: [shade(dark), shade(0)]),
                                                         startPoint: CGPoint(x: yaw > 0 ? -h : h, y: 0),
                                                         endPoint: CGPoint(x: yaw > 0 ? h : -h, y: 0)))
        }
        if sheen > -1.2, sheen < 1.2 {
            let p = sheen * size * 1.1
            var gloss = inner
            gloss.blendMode = .plusLighter
            gloss.fill(Path(box), with: .linearGradient(sheenGradient, startPoint: CGPoint(x: p - h, y: -h), endPoint: CGPoint(x: p + h, y: h)))
        }
        c.stroke(Path(roundedRect: box.insetBy(dx: 0.5, dy: 0.5), cornerRadius: radius, style: .circular),
                 with: .color(.white.opacity(0.55)), lineWidth: 1)
    }

    /// The pen's rainbow (`MG`), along the path from x 18 to 605.
    static let penGradient = Gradient(colors: FirstHello.colors)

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

    /// The clear cut (`halo()`): the written line, stroked out of the layer (the screen shows
    /// through), 30 path units wide at 0.45, then 20 at 0.9, so the covers and the silk part
    /// around the word drawn on top. It fades with the word (`wordFade`).
    static func drawCut(_ context: GraphicsContext, _ path: Path, opacity o: Double) {
        guard o > 0 else { return }
        var c = context
        c.translateBy(x: origin.x, y: origin.y)
        c.scaleBy(x: scale, y: scale)
        c.blendMode = .destinationOut
        for (width, alpha) in [(30.0, 0.45), (20.0, 0.9)] {
            var s = c
            s.opacity = alpha * o
            s.stroke(path, with: .color(.black), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
    }

    /// The part of the word's line written at `t` (nil before the pen starts).
    static func writtenLine(at t: Double) -> Path? {
        let w = written(at: t)
        guard w > 0 else { return nil }
        let share = min(1, w * shape.length / max(shape.mainLength, 1))
        return share >= 1 ? shape.main : shape.main.trimmedPath(from: 0, to: share)
    }

    /// #1203: the part of the silk drawn on the dark screen, as Hello draws it. `cut` draws the
    /// word's clear cut, which must part this silk too (Codex P2 on a1f843b). So each part is drawn
    /// in its own clear layer with the cut: the added light ('lighter') is added to the screen as
    /// one layer, which adds the same as stroke by stroke; the normal part is laid on normally.
    static func drawScreenSilk(_ context: inout GraphicsContext, clock: Double, opacity: Double, light: Double, yScale: Double,
                               cut: (GraphicsContext) -> Void) {
        guard opacity > 0 else { return }
        if light < 1 {
            var added = context
            added.blendMode = .plusLighter
            added.drawLayer { layer in
                FirstHello.drawSilk(&layer, clock: clock, opacity: opacity * (1 - light), light: 0, yScale: yScale)
                cut(layer)
            }
        }
        if light > 0 {
            context.drawLayer { layer in
                FirstHello.drawSilk(&layer, clock: clock, opacity: opacity * light, light: 1, yScale: yScale)
                cut(layer)
            }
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

/// Which cover each flowing slot shows (`FirstRunPicks`): each album at most once on the screen,
/// fixed as the slot fades in (CTO: no pop-in, no swap in flight). Also counts the loaded covers
/// for the play log lines.
@MainActor final class FirstMusicPicks {
    private(set) var picks = FirstRunPicks()
    /// The loaded covers at the pen start, of the covers known then; the lines went out.
    var atPen: Int?, atPenOf = 0, logged = false, flowLogged = false
    /// Build 140 (log only): the exit fade's frames with a card drawn empty.
    var exitFrames = FirstRunExitFrames()

    /// The slots on the screen at `t` with their covers.
    func frame(at t: Double, covers: [String], ready: Set<String>) -> [(slot: Int, cover: String)] {
        picks.frame(at: t, covers: covers, ready: ready)
    }

    /// A slot's x at `t`: its own speed from 15 albums, else 85 units a second for all.
    func x(_ slot: Int, at t: Double, albums: Int) -> Double { picks.x(slot, at: t, albums: albums) }

    /// The covers to look up: the flow's list, then the covers slots hold that left the list (a
    /// later small read comes first and cuts the list), so a slot keeps its picture while the
    /// cover is in memory (Codex P2 of first run v2).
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
/// "Music" stands written on the light screen with no flowing covers, and Hello cross-fades to it.
struct FirstMusicView: View {
    let flow: FirstRunFlow
    /// The silk's clock goes on from the opening's (Hello's) start.
    let helloAt: Double
    @Environment(\.pocketMeasures.screenHeight) private var screenHeight
    /// #1167: on the Duo's 4:3 screen the silk and the covers at 0.74 of their heights and the
    /// word's middle at 106 (`PocketMeasures.welcomeSilk`, `welcomeWordY`); elsewhere 1 and 142.
    @Environment(\.pocketMeasures.welcomeSilk) private var welcomeSilk
    @Environment(\.pocketMeasures.welcomeWordY) private var welcomeWordY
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
            if let start = flow.startAt, FirstMusic.drawsScene(now: now, flow: flow, over: over) {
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

    /// The person's covers that are in memory, in the flow's order, and the ones slots hold.
    private func loadedCovers() -> (ready: [String], images: [String: CGImage]) {
        var ready: [String] = [], images: [String: CGImage] = [:]
        for id in picks.sources(flow.covers) {
            guard images[id] == nil, let image = artwork.image(for: id) else { continue }
            ready.append(id)
            images[id] = image
        }
        return (ready, images)
    }

    /// The play log lines (counts and times only): the loaded covers at the pen start (1.15 s) and
    /// at the end of the writing; the flow's covers as the exit starts.
    private func countCovers(_ ready: [String], now: Double, t: Double) {
        guard fixedTime == nil, let coverLog else { return }
        let listed = Set(flow.covers)
        let loaded = ready.filter { listed.contains($0) }.count
        if picks.atPen == nil, t >= 1.15 { picks.atPen = loaded; picks.atPenOf = listed.count }
        if !picks.logged, t >= FirstMusic.read {
            picks.logged = true
            var knownMs: Int?
            if let came = flow.coversAt, let start = flow.startAt { knownMs = Int((max(0, came - start) * 1000).rounded()) }
            coverLog(FirstRunPicks.logLine(albums: flow.covers.count, knownMs: knownMs, atPen: picks.atPen ?? loaded,
                                           atPenOf: picks.atPen == nil ? listed.count : picks.atPenOf, atEnd: loaded))
        }
        if !picks.flowLogged, let exitAt = flow.exitAt, now >= exitAt {
            picks.flowLogged = true
            let p = picks.picks
            coverLog(FirstRunPicks.flowLine(albums: flow.covers.count, shown: p.drawn, empty: p.empty, again: p.repeats))
        }
    }

    /// Build 140 (log only): in each frame of the exit until the cards have faded out, the cards
    /// that show a cover with no picture in memory (drawn empty); the line once they have faded.
    private func countExitFrames(_ shown: [(slot: Int, cover: String)], images: [String: CGImage], now: Double, asks: Bool) {
        guard fixedTime == nil, let coverLog, let exitAt = flow.exitAt, now >= exitAt, !picks.exitFrames.logged else { return }
        if asks {
            picks.exitFrames.frame(at: now, emptyCards: shown.filter { images[$0.cover] == nil }.count)
        } else if let line = picks.exitFrames.end() {
            coverLog(line)
        }
    }

    private func scene(now: Double, t: Double) -> some View {
        let still = reduceMotion
        let live = fixedTime == nil
        if live { record(phase: phase(now: now, t: t), date: now) }
        let fade = FirstMusic.fade(at: now, exitAt: flow.exitAt)
        // Set 139 fault 1: once the covers have faded out, the flow asks for none (each lookup of a
        // cover the cache dropped starts a load) and starts no slot.
        let asks = FirstMusic.asksCovers(at: now, exitAt: flow.exitAt)
        let (ready, images) = asks ? loadedCovers() : ([], [:])
        let shown: [(slot: Int, cover: String)] = still || !asks ? [] : picks.frame(at: t, covers: flow.covers, ready: Set(ready))
        let places = Dictionary(uniqueKeysWithValues: shown.map { ($0.slot, picks.x($0.slot, at: t, albums: flow.covers.count)) })
        countCovers(ready, now: now, t: t)
        countExitFrames(shown, images: images, now: now, asks: asks)
        let clock = max(0, now - helloAt)
        let letGo = still ? 1 : FirstMusic.letGo(at: t)
        let helloTime = FirstMusic.helloTime(flow, helloAt: helloAt)
        let camera = FirstMusic.letGoCamera(letGo, helloTime: helloTime, screenHeight: screenHeight)
        let tone = still ? 1 : FirstMusic.tone(at: t)
        let line = FirstMusic.line(at: now, flow)
        let recorder = live && report != nil ? frames : nil
        return ZStack(alignment: .topLeading) {
            SwiftUI.Canvas { context, size in
                let started = CACurrentMediaTime()
                FirstHello.drawBackground(&context, size: size, glow: 1 - letGo)
                FirstMusic.drawLight(&context, size: size, opacity: still ? 1 : FirstMusic.light(at: t))
                let silkLight = still ? 1 : FirstMusic.blend(at: t)
                // #1203: the silk goes on from Hello's own fade in, so Allow changes nothing in it.
                let silkOpacity = (still ? 1 : 1 + 0.25 * FirstHello.smooth(t / 1.1)) * fade
                    * (still ? 1 : FirstHello.silk(at: helloTime + t))
                let inLayer = still ? 1 : FirstMusic.silkInLayer(at: t)
                let setAt = (flow.allSetAt ?? flow.exitAt ?? now) - (flow.startAt ?? now)
                // The covers ride the same (slowed) waves as the silk; only their x moves on
                // the plain clock (Designer 2, 12-19: the mock had them on the plain clock).
                let waves = still ? 0 : FirstMusic.silkClock(clock, t: t, setAt: setAt)
                // #1203: while the screen is dark the silk is drawn on it as Hello draws it; it
                // moves into the clear layer as the screen turns light.
                // The word's clear cut parts it too (Codex P2 on a1f843b).
                if inLayer < 1 {
                    let wordFade = FirstMusic.wordFade(at: now, exitAt: flow.exitAt), wordY = welcomeWordY - 142
                    FirstMusic.drawScreenSilk(&context, clock: waves, opacity: silkOpacity * (1 - inLayer), light: silkLight,
                                              yScale: welcomeSilk) { layer in
                        guard let line = FirstMusic.writtenLine(at: t) else { return }
                        var word = layer
                        word.translateBy(x: 0, y: wordY)
                        FirstMusic.drawCut(word, line, opacity: wordFade)
                    }
                }
                // The mock draws the silk, the pen and the covers on one clear canvas over the
                // screens: its added light ('lighter') adds to that canvas only, so on the light
                // screen it stays colored and never washes out to white.
                context.drawLayer { layer in
                    if inLayer > 0 {
                        FirstHello.drawSilk(&layer, clock: waves, opacity: silkOpacity * inLayer, light: silkLight,
                                            yScale: welcomeSilk)
                    }
                    drawFlow(&layer, t: still ? FirstMusic.read + 1 : t, clock: waves, fade: fade,
                             wordFade: FirstMusic.wordFade(at: now, exitAt: flow.exitAt), still: still,
                             images: images, shown: shown) { places[$0] ?? 650 }
                }
                recorder?.draw(CACurrentMediaTime() - started)
            }
            // Hello lets go of its light (the camera goes back to 1 as it does).
            if letGo < 1 || still {
                FirstHelloWord(written: still ? 1 : FirstMusic.helloWritten(at: t, helloTime: helloTime), glint: nil, from: still ? 0 : letGo)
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

    /// The flowing covers along the silk waves, the clear cut, then the pen (`flow()`), on the
    /// layer the silk is on.
    private func drawFlow(_ context: inout GraphicsContext, t: Double, clock: Double, fade: Double, wordFade: Double, still: Bool,
                          images: [String: CGImage], shown: [(slot: Int, cover: String)], x place: (Int) -> Double) {
        // The covers as glossy cards (chip 11), in the mock's canvas units, the far ones (low z)
        // first: near cards pass far ones on top.
        if !still, t >= FirstRunPicks.w0 {
            var px = context
            px.scaleBy(x: 0.5, y: 0.5)
            let slots = FirstRunPicks.slots, shadows = FirstMusic.shadows, light = FirstMusic.light(at: t)
            for (i, id) in shown.sorted(by: { slots[$0.slot].z < slots[$1.slot].z }) {
                guard let image = images[id] else { continue }  // it left memory: none drawn
                let slot = slots[i], x = place(i)
                let (wave, angle) = FirstMusic.onWave(slot, x: x, waves: clock)
                let y = wave * welcomeSilk
                let look = FirstMusic.cardLook(slot, index: i, t: t, x: x, angle: angle)
                let shadow = shadows[i].map { (image: context.resolve(Image(decorative: $0.image, scale: 1)), pad: $0.pad, base: slot.size) }
                FirstMusic.drawCard(px, context.resolve(Image(decorative: image, scale: 1)), shadow: shadow, x: x, y: y,
                                    angle: angle, size: look.size, alpha: look.alpha * fade, yaw: look.yaw, sheen: look.sheen,
                                    z: slot.z, light: light)
            }
        }
        // The word in front: the clear cut, then the pen (`pen()`), in path units: the part
        // written, then the i dot at the end. No dim after "You’re all set": full until its one fade.
        guard let line = FirstMusic.writtenLine(at: t) else { return }
        let light = FirstMusic.blend(at: t)
        let shape = FirstMusic.shape
        let dot = FirstMusic.dot(at: t)
        var word = context
        word.translateBy(x: 0, y: welcomeWordY - 142)  // the word's middle is at 142 in its own drawing
        FirstMusic.drawCut(word, line, opacity: wordFade)
        FirstMusic.drawPen(word, line, opacity: wordFade, light: light)
        if dot > 0 { FirstMusic.drawPen(word, shape.dot, opacity: wordFade * dot, light: light) }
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
