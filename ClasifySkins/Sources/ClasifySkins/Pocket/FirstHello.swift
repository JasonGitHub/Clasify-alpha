import ClasifyCore
import QuartzCore
import SwiftUI

/// iPhone first run "Fade in" (Jason's build OK 05:55 JST 12-18, mock 26). Hello writes once:
/// the mock's `hello()` in mode N. Times are in seconds since Hello starts writing (after the
/// opening when it plays). All values come from `mock-26-app.js`; these functions only shape time.
enum FirstHello {
    /// The opening's length before Hello starts (`ID[2]`).
    static let opening = 1.75
    /// The pen starts after `lead` and writes in `write` (`WRITE`). The word rests 1.24 times its
    /// size (`ZR`).
    static let lead = 0.2, write = 2.3, zoom: CGFloat = 1.24
    /// The center glow and the tip come 0.5 s after the writing.
    static var glowAt: Double { lead + write + 0.5 }
    /// The mock's word sits 4.21 units under the screen's middle (`#word` top 106.46 on 284.5).
    static let wordDrop: CGFloat = 4.2133
    /// The silk's ribbons: two bands of 34 (`silk()`).
    static let ribbons = 34
    /// The hello colors (`RBW`), as `PocketHello.nano`.
    static let colors: [Color] = ([0x8e5cc6, 0x2d8be0, 0x3fb6c9, 0x5cc24a, 0xf2c230, 0xf28a30, 0xe65c9c] as [UInt32]).map { Color(hex: $0) }

    /// smoothstep, as the mock's `sm`.
    static func smooth(_ x: Double) -> Double {
        let x = min(max(x, 0), 1)
        return x * x * (3 - 2 * x)
    }

    /// How much of the word is written at `t`: the hand's speed (`hand()`) from 0.2 s for 2.3 s.
    static func written(at t: Double) -> Double { hand((t - lead) / write) }

    /// The silk's opacity (`sm((t+.4)/1.4)`): already faint when Hello starts.
    static func silk(at t: Double) -> Double { smooth((t + 0.4) / 1.4) }

    /// "Press center button to begin" with the glow: a 0.4 s fade in.
    static func tip(at t: Double) -> Double { min(max((t - glowAt) / 0.4, 0), 1) }

    /// The short drop of light along the word, 0.1 s after the writing, in 1.1 s; 5 % of the path.
    static func glint(at t: Double) -> ClosedRange<Double>? {
        let g = (t - lead - write - 0.1) * 1.9 / 1.1
        guard g >= 0, g <= 1.9 else { return nil }
        let start = -0.1 + 1.2 * g / 1.9
        let (lower, upper) = (max(start, 0), min(start + 0.05, 1))
        return upper > lower ? lower...upper : nil
    }

    // MARK: The hand (the mock's `HAND`): slower in the tight turns, faster on the long strokes.

    /// The hello path's polyline, in path units, fine enough for its length.
    static let polyline: [CGPoint] = {
        var points: [CGPoint] = [Hello.curves.start]
        var from: CGPoint = Hello.curves.start
        for (c1, c2, end) in Hello.curves.curves {
            for i in 1...48 { points.append(bezier(from, c1, c2, end, CGFloat(i) / 48)) }
            from = end
        }
        return points
    }()

    /// A point of the cubic curve from `p0` to `p3` at `u`.
    static func bezier(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint, _ u: CGFloat) -> CGPoint {
        let m: CGFloat = 1 - u
        let a: CGFloat = m * m * m
        let b: CGFloat = 3 * m * m * u
        let c: CGFloat = 3 * m * u * u
        let d: CGFloat = u * u * u
        let x: CGFloat = a * p0.x + b * p1.x + c * p2.x + d * p3.x
        let y: CGFloat = a * p0.y + b * p1.y + c * p2.y + d * p3.y
        return CGPoint(x: x, y: y)
    }

    /// `count + 1` points at equal steps of length along `line`, and the line's length.
    static func resample(_ line: [CGPoint], count: Int) -> (points: [CGPoint], length: Double) {
        var along = [0.0]
        for (a, b) in zip(line, line.dropFirst()) { along.append(along[along.count - 1] + Double(hypot(b.x - a.x, b.y - a.y))) }
        let length = along[along.count - 1]
        var points: [CGPoint] = [], j = 0
        for i in 0...count {
            let s = length * Double(i) / Double(count)
            while j < along.count - 2 && along[j + 1] < s { j += 1 }
            let span = along[j + 1] - along[j], f = span > 0 ? CGFloat((s - along[j]) / span) : 0
            points.append(CGPoint(x: line[j].x + (line[j + 1].x - line[j].x) * f, y: line[j].y + (line[j + 1].y - line[j].y) * f))
        }
        return (points, length)
    }

    /// The hand's time table: `table[i]` is the time share at which the pen reaches i / 400 of
    /// the word's length.
    static let table: [Double] = {
        let n = 400
        let (pt, length) = resample(polyline, count: n)
        let theta = (0..<n).map { atan2(Double(pt[$0 + 1].y - pt[$0].y), Double(pt[$0 + 1].x - pt[$0].x)) }
        var k = (0..<n).map { i -> Double in
            guard i > 0 else { return 0 }
            var d = theta[i] - theta[i - 1]
            while d > .pi { d -= 2 * .pi }
            while d < -.pi { d += 2 * .pi }
            return abs(d) / (length / Double(n))
        }
        for _ in 0..<3 {
            k = k.indices.map { i in
                let near = (max(0, i - 8)...min(n - 1, i + 8)).map { k[$0] }
                return near.reduce(0, +) / Double(near.count)
            }
        }
        var t = [0.0]
        for i in 0..<n {
            let edge = min(1, 0.35 + Double(min(i, n - 1 - i)) / (Double(n) * 0.06))
            t.append(t[i] + (1 + 14 * k[i]) / edge)
        }
        return t.map { $0 / t[n] }
    }()

    /// The share of the word written at time share `u`.
    static func hand(_ u: Double) -> Double {
        if u <= 0 { return 0 }
        if u >= 1 { return 1 }
        var lo = 0, hi = table.count - 1
        while hi - lo > 1 {
            let m = (lo + hi) / 2
            if table[m] < u { lo = m } else { hi = m }
        }
        return (Double(lo) + (u - table[lo]) / (table[hi] - table[lo])) / Double(table.count - 1)
    }

    // MARK: The camera: one camera for the word, close on the pen while it starts.

    /// The word's points, smoothed (the mock's `PS`), in path units.
    static let smoothed: [CGPoint] = {
        let pt = resample(polyline, count: 600).points
        return pt.indices.map { i in
            var x: CGFloat = 0, y: CGFloat = 0
            for q in -45...45 {
                let p = pt[min(600, max(0, i + q))]
                x += p.x; y += p.y
            }
            return CGPoint(x: x / 91, y: y / 91)
        }
    }()

    /// The word's top left on the screen, in units.
    static func wordOrigin(screenHeight: CGFloat) -> CGPoint {
        CGPoint(x: (Pocket.screenWidth - Hello.size.width) / 2, y: screenHeight / 2 - Hello.size.height / 2 + wordDrop)
    }

    /// The camera at `t`: the word's scale and its offset (a point p of the screen goes to
    /// offset + scale x p).
    static func camera(at t: Double, screenHeight: CGFloat) -> (scale: CGFloat, offset: CGSize) {
        let ce = min(max((t - lead) / (write + 0.3), 0), 1)
        let bb = CGFloat(smooth(ce / 0.2) * (1 - smooth((ce - 0.3) / 0.7)))
        let z = zoom * (1 + 1.35 * bb)
        let at = min(max(written(at: t), 0), 1) * 600, i = min(599, Int(at)), f = CGFloat(at - Double(i))
        let a = smoothed[i], b = smoothed[i + 1], o = wordOrigin(screenHeight: screenHeight)
        let unit = CGFloat(Hello.unit)
        let px: CGFloat = a.x + (b.x - a.x) * f, py: CGFloat = a.y + (b.y - a.y) * f
        let focus = CGPoint(x: o.x + px * unit, y: o.y + py * unit)
        let (mx, my) = (Pocket.screenWidth / 2, screenHeight / 2)
        let rx = mx + (focus.x - mx) * zoom, ry = my + (focus.y - my) * zoom
        let cx = rx + (mx - rx) * bb * 0.9, cy = ry + (my - ry) * bb * 0.9
        return (z, CGSize(width: cx - z * focus.x, height: cy - z * focus.y))
    }

    // MARK: The silk

    /// One ribbon's height at x (the mock's canvas, 2 px a unit): `band` 0 or 1, `f` its place in
    /// the band, `clock` the silk's seconds.
    static func ribbon(_ band: Int, _ f: Double, x: Double, clock: Double) -> Double {
        let cy: Double = band == 1 ? 392 : 330, ph = clock * (band == 1 ? 0.21 : 0.16) + Double(band) * 2.1
        let tw: Double = sin(ph * 1.3 + f * 3.1)
        let amp: Double = 58 + 46 * sin(ph * 0.7 + f * 2.2)
        let u: Double = x / 600
        let twist: Double = (f - 0.5) * 90 * tw
        let wave: Double = amp * sin(u * 5.2 + ph + f * 0.9)
        let ripple: Double = 22 * sin(u * 11 - ph * 1.6 + f * 2)
        let slope: Double = (u - 0.5) * (band == 1 ? -80 : 120)
        return cy + twist + wave + ripple - slope
    }

    /// The silk: thin ribbons of light in the hello colors, added as light on the dark screen.
    /// `light` (the mock's `SW`, PR C): on the light screen the ribbons are drawn normally, not
    /// added, at 1.25 times their strength.
    static func drawSilk(_ context: inout GraphicsContext, clock: Double, opacity: Double, light: Double = 0) {
        guard opacity > 0 else { return }
        let shading = GraphicsContext.Shading.linearGradient(
            Gradient(colors: colors), startPoint: .zero, endPoint: CGPoint(x: Pocket.screenWidth, y: 0))
        for band in 0..<2 {
            for i in 0..<ribbons {
                let f = Double(i) / Double(ribbons - 1)
                let strength = (band == 1 ? 0.15 : 0.24) * (0.35 + 0.65 * sin(.pi * f))
                var path = Path()
                for x in stride(from: -20.0, through: 620, by: 12) {
                    let p = CGPoint(x: x / 2, y: ribbon(band, f, x: x, clock: clock) / 2)
                    if x == -20 { path.move(to: p) } else { path.addLine(to: p) }
                }
                if light < 1 {
                    context.blendMode = .plusLighter
                    context.opacity = opacity * strength * (1 - light)
                    context.stroke(path, with: shading, lineWidth: 0.55)
                }
                if light > 0 {
                    context.blendMode = .normal
                    context.opacity = opacity * strength * light * 1.25
                    context.stroke(path, with: shading, lineWidth: 0.55)
                }
            }
        }
        context.opacity = 1
        context.blendMode = .normal
    }

    /// The dark screen (`BGS.a`): radial-gradient(120% 95% at 50% 46%, #1b2433, #0c1018 55%,
    /// #05070b), and the soft blue glow behind the word, 300 x 188 at the middle. PR C: the glow
    /// fades out as Hello lets go of its light (`glow`).
    static func drawBackground(_ context: inout GraphicsContext, size: CGSize, glow strength: Double = 1) {
        func ellipse(_ context: GraphicsContext, center: CGPoint, rx: CGFloat, ry: CGFloat, _ gradient: Gradient) {
            var c = context
            c.translateBy(x: center.x, y: center.y)
            c.scaleBy(x: 1, y: ry / rx)
            c.fill(Path(CGRect(x: -2000, y: -2000, width: 4000, height: 4000)),
                   with: .radialGradient(gradient, center: .zero, startRadius: 0, endRadius: rx))
        }
        ellipse(context, center: CGPoint(x: size.width / 2, y: size.height * 0.46), rx: size.width * 1.2, ry: size.height * 0.95,
                Gradient(stops: [.init(color: Color(hex: 0x1b2433), location: 0), .init(color: Color(hex: 0x0c1018), location: 0.55),
                                 .init(color: Color(hex: 0x05070b), location: 1)]))
        // radial-gradient(closest-side, rgba(140,170,255,.16), transparent) in a 300 x 188 box.
        guard strength > 0 else { return }
        let blue = Color(red: 140 / 255, green: 170 / 255, blue: 1)
        var glow = context
        glow.opacity = strength
        glow.clip(to: Path(ellipseIn: CGRect(x: 0, y: size.height / 2 - 94, width: size.width, height: 188)))
        ellipse(glow, center: CGPoint(x: size.width / 2, y: size.height / 2), rx: size.width / 2, ry: 94,
                Gradient(colors: [blue.opacity(0.16), blue.opacity(0)]))
    }
}

/// The first run's Hello (mock 26 mode N): the dark screen with the moving silk; the pen writes
/// "hello" once in its rainbow line, close up at the start; a short glint; then the center glows
/// and "Press center button to begin" shows. With Reduce Motion the word and the silk are still,
/// and the tip shows after 2 s (as built).
struct FirstHelloView: View {
    @Environment(\.pocketMeasures.screenHeight) private var screenHeight
    let helloAt: Double
    var waiting = false
    /// The opening plays first: Hello writes from 1.75 s.
    var opens = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.animationTime) private var fixedTime
    @Environment(\.pocketMeasures.effectInterval) private var effectInterval
    @Environment(\.pocketPreview) private var preview
    @Environment(\.firstRunFrames) private var report
    @State private var frames = FirstRunFrameRecorder()

    var body: some View {
        if preview {
            PocketHello(helloAt: helloAt, waiting: waiting)
        } else {
            TimelineView(.animation(minimumInterval: effectInterval ?? 1.0 / 60, paused: fixedTime != nil || waiting)) { context in
                let clock = Hello.elapsed(at: fixedTime ?? context.date.timeIntervalSinceReferenceDate, since: helloAt, waiting: waiting)
                screen(clock: clock, t: clock - (opens && !reduceMotion ? FirstHello.opening : 0))
            }
            .frame(width: Pocket.screenWidth, height: screenHeight)
            .accessibilityElement()
            .accessibilityLabel("Hello. Press center button to begin.")
        }
    }

    /// `clock`: seconds since the opening (or Hello) started; `t`: since Hello started.
    private func screen(clock: Double, t: Double) -> some View {
        let still = reduceMotion
        let record = fixedTime == nil && report != nil ? frames : nil
        record?.frame(clock: clock, t: t, opens: opens, report: report)
        let camera = still ? (scale: FirstHello.zoom, offset: CGSize(width: Pocket.screenWidth / 2 * (1 - FirstHello.zoom),
                                                                        height: screenHeight / 2 * (1 - FirstHello.zoom)))
                           : FirstHello.camera(at: t, screenHeight: screenHeight)
        return ZStack(alignment: .topLeading) {
            SwiftUI.Canvas { context, size in
                let start = CACurrentMediaTime()
                FirstHello.drawBackground(&context, size: size)
                FirstHello.drawSilk(&context, clock: still ? 0 : clock, opacity: still ? 1 : FirstHello.silk(at: t))
                record?.draw(CACurrentMediaTime() - start)
            }
            FirstHelloWord(written: still ? 1 : FirstHello.written(at: t), glint: still ? nil : FirstHello.glint(at: t))
                .offset(x: FirstHello.wordOrigin(screenHeight: screenHeight).x, y: FirstHello.wordOrigin(screenHeight: screenHeight).y)
                .frame(width: Pocket.screenWidth, height: screenHeight, alignment: .topLeading)
                .scaleEffect(camera.scale, anchor: .topLeading)
                .offset(camera.offset)
            PocketScreen.toastBox(bottom: 16) { Text("Press center button to begin").pocketFont(Pocket.toastType) }
                .frame(width: Pocket.screenWidth, height: screenHeight, alignment: .bottom)
                .opacity(still ? Hello.text(at: t, reduceMotion: true) : FirstHello.tip(at: t))
        }
        .frame(width: Pocket.screenWidth, height: screenHeight)
        .clipped()
    }
}

/// The word in the mock's mode N layers (`#L4`), in path units: a soft color glow under it, a
/// shadow, the rainbow line with a darker edge, a white shine and a thin top line; the glint.
struct FirstHelloWord: View {
    let written: Double
    let glint: ClosedRange<Double>?
    /// PR C: Hello lets go of its light from its start (the mock's dash offset in `ym()`).
    var from: Double = 0

    var body: some View {
        let rainbow = HelloGlass.across(PocketHello.nano)
        ZStack {
            if written > from {
                layer(rainbow, opacity: 0.5, width: 13, y: 7, blur: 3.2)
                layer(Color(hex: 0x1b2a40), opacity: 0.16, width: 11, y: 3.5, blur: 3.2)
                layer(rainbow, opacity: 1, width: 11, blur: 0.35)
                layer(Color(hex: 0x0c1830), opacity: 0.24, width: 11, blur: 0.35)
                layer(rainbow, opacity: 1, width: 9.2, y: -0.3, blur: 0.35)
                layer(Color.white, opacity: 0.22, width: 4.5, y: -2.2, blur: 1.1)
                layer(Color.white, opacity: 0.75, width: 1.7, y: -3, blur: 1.1)
            }
            if let glint {
                HelloWord().trim(from: glint.lowerBound, to: glint.upperBound)
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 5 * Hello.unit, lineCap: .butt, lineJoin: .round))
                    .offset(y: -2 * Hello.unit)
                    .blur(radius: 1.1 * Hello.unit)
            }
        }
        .frame(width: Hello.size.width, height: Hello.size.height)
    }

    private func layer(_ style: some ShapeStyle, opacity: Double, width: Double, y: Double = 0, blur: Double) -> some View {
        HelloWord().trim(from: from, to: written)
            .stroke(style, style: StrokeStyle(lineWidth: width * Hello.unit, lineCap: .round, lineJoin: .round))
            .opacity(opacity)
            .offset(y: y * Hello.unit)
            .blur(radius: blur * Hello.unit)
    }
}

// MARK: - The opening (mock 26 `intro()` with `IV=2`)

/// One line of light draws the wheel, then the screen's frame; the wheel labels light up as it
/// passes; the screen flickers on. Times in seconds since the opening started.
enum Opening {
    /// Everything has its built look from here (the flicker ends at 2.12 s).
    static let end = 2.2
    /// The labels' light has died down by here.
    static let labelsEnd = 4.0
    /// The screen's frame: 2 points outside the screen, 8 point corners (`PhoneBezel`'s values;
    /// its own are on the main actor).
    static let rim: CGFloat = 2, corner: CGFloat = 8

    static func drawn(at t: Double) -> Double { Hello.ease((t - 0.1) / 1.55) }
    /// The line's own opacity: it fades from 1.6 s in 0.45 s.
    static func line(at t: Double) -> Double { 1 - FirstHello.smooth((t - 1.6) / 0.45) }
    /// The screen and its frame come in from 1.5 s in 0.35 s.
    static func screen(at t: Double) -> Double { FirstHello.smooth((t - 1.5) / 0.35) }
    /// The black over the screen; it flickers off from 1.62 s.
    static func dark(at t: Double) -> Double { 1 - flick((t - 1.62) / 0.5) }
    /// The wheel shows as the line closes its circle (`circle`: the circle's share of the line).
    static func wheel(drawn: Double, circle: Double) -> Double { FirstHello.smooth((drawn - circle * 0.82) / (circle * 0.3)) }

    static func flick(_ u: Double) -> Double {
        if u <= 0 { return 0 }
        if u < 0.12 { return 0.55 }
        if u < 0.26 { return 0.12 }
        if u < 0.36 { return 0.7 }
        if u < 0.44 { return 0.4 }
        return 0.4 + 0.6 * FirstHello.smooth((u - 0.44) / 0.56)
    }

    /// When the line passes the label at share `f` of the circle (the mock's `LT`).
    static func labelTime(_ f: Double, circle: Double) -> Double {
        let share = f * circle
        var lo = 0.0, hi = 1.0
        for _ in 0..<40 {
            let m = (lo + hi) / 2
            if Hello.ease(m) < share { lo = m } else { hi = m }
        }
        return 0.1 + lo * 1.55
    }

    /// A label `dt` seconds after the line passed it: its opacity and its light (0 to 1).
    static func label(at dt: Double) -> (opacity: Double, glow: Double) {
        guard dt >= 0 else { return (0, 0) }
        let glow = dt < 0.05 ? dt / 0.05 : dt < 0.38 ? 1 : exp(-(dt - 0.38) / 0.6)
        return (min(dt / 0.03, 1), glow)
    }

    /// The labels' places on the circle, from its top, clockwise.
    static func share(_ zone: ClickWheel.Zone) -> Double {
        switch zone {
        case .next: 0.25
        case .play: 0.5
        case .prev: 0.75
        case .menu, .center: 0.97
        }
    }

    /// The line: the wheel's circle from its top, clockwise, up to the screen's frame (2 points
    /// outside the screen, 8 point corners), then around the frame, as the mock's `ip`.
    static func path(_ look: PhoneLook) -> Path {
        let c = CGPoint(x: look.wheel.midX, y: look.wheel.midY), r = look.wheel.width / 2, k = 0.5523 * r
        var p = Path()
        p.move(to: CGPoint(x: c.x, y: c.y - r))
        p.addCurve(to: CGPoint(x: c.x + r, y: c.y), control1: CGPoint(x: c.x + k, y: c.y - r), control2: CGPoint(x: c.x + r, y: c.y - k))
        p.addCurve(to: CGPoint(x: c.x, y: c.y + r), control1: CGPoint(x: c.x + r, y: c.y + k), control2: CGPoint(x: c.x + k, y: c.y + r))
        p.addCurve(to: CGPoint(x: c.x - r, y: c.y), control1: CGPoint(x: c.x - k, y: c.y + r), control2: CGPoint(x: c.x - r, y: c.y + k))
        p.addCurve(to: CGPoint(x: c.x, y: c.y - r), control1: CGPoint(x: c.x - r, y: c.y - k), control2: CGPoint(x: c.x - k, y: c.y - r))
        let f = look.screen.insetBy(dx: -Opening.rim, dy: -Opening.rim), q = Opening.corner, kq = 0.5523 * q
        p.addLine(to: CGPoint(x: c.x, y: f.maxY))
        p.addLine(to: CGPoint(x: f.maxX - q, y: f.maxY))
        p.addCurve(to: CGPoint(x: f.maxX, y: f.maxY - q), control1: CGPoint(x: f.maxX - q + kq, y: f.maxY), control2: CGPoint(x: f.maxX, y: f.maxY - q + kq))
        p.addLine(to: CGPoint(x: f.maxX, y: f.minY + q))
        p.addCurve(to: CGPoint(x: f.maxX - q, y: f.minY), control1: CGPoint(x: f.maxX, y: f.minY + q - kq), control2: CGPoint(x: f.maxX - q + kq, y: f.minY))
        p.addLine(to: CGPoint(x: f.minX + q, y: f.minY))
        p.addCurve(to: CGPoint(x: f.minX, y: f.minY + q), control1: CGPoint(x: f.minX + q - kq, y: f.minY), control2: CGPoint(x: f.minX, y: f.minY + q - kq))
        p.addLine(to: CGPoint(x: f.minX, y: f.maxY - q))
        p.addCurve(to: CGPoint(x: f.minX + q, y: f.maxY), control1: CGPoint(x: f.minX, y: f.maxY - q + kq), control2: CGPoint(x: f.minX + q - kq, y: f.maxY))
        p.addLine(to: CGPoint(x: c.x, y: f.maxY))
        return p
    }

    /// The circle's length and the whole line's length, in points.
    static func lengths(_ look: PhoneLook) -> (circle: Double, total: Double) {
        let f = look.screen.insetBy(dx: -Opening.rim, dy: -Opening.rim), q = Double(Opening.corner)
        let circle = Double.pi * Double(look.wheel.width)
        let up = Double(look.wheel.minY - f.maxY)
        let frame = 2 * (Double(f.width) - 2 * q) + 2 * (Double(f.height) - 2 * q) + 2 * .pi * q
        return (circle, circle + up + frame)
    }
}

/// The opening, for the phone's parts: when it started, whether the device has not arrived
/// yet (it waits at its start), and the circle's share of the line (for the labels).
struct FirstRunOpening: Equatable, Sendable {
    var from: Double
    var waiting = false
    var circle = 0.3755

    func time(at now: Double) -> Double { waiting ? 0 : max(0, now - from) }
}

extension EnvironmentValues {
    /// The first run's opening plays (iPhone). Nil: no opening; every part as built.
    @Entry var firstRunOpening: FirstRunOpening? = nil
    /// First run "Fade in" (log only): the iPhone app gets each part's frame times and draw times
    /// here (`FirstRunFrames`). Nil on the Mac and in the tests: then nothing is measured.
    @Entry public var firstRunFrames: (@MainActor @Sendable (_ phase: String, _ times: [Double], _ draws: [Double]) -> Void)? = nil
}

/// A part of the phone during the opening: the screen and its frame fade in; the wheel fades in
/// and grows from 94 %. After the opening, the part as built; the clock stops.
struct OpeningPart: ViewModifier {
    enum Part { case screen, wheel }
    let part: Part
    @Environment(\.firstRunOpening) private var opening
    @Environment(\.animationTime) private var fixedTime
    @State private var over = false

    // One shape in every case, so the screen and the wheel keep their identity (and their
    // state) when the opening ends.
    func body(content: Content) -> some View {
        let on = opening != nil && !over
        TimelineView(.animation(paused: !on || fixedTime != nil || opening?.waiting == true)) { context in
            let t = opening?.time(at: fixedTime ?? context.date.timeIntervalSinceReferenceDate) ?? Opening.end
            let shown = !on ? 1 : part == .screen ? Opening.screen(at: t)
                : Opening.wheel(drawn: Opening.drawn(at: t), circle: opening?.circle ?? 1)
            content
                .opacity(shown)
                .scaleEffect(part == .wheel ? 0.94 + 0.06 * shown : 1)
                .task(id: on && t >= Opening.end) { if on, fixedTime == nil, t >= Opening.end { over = true } }
        }
    }
}

/// The black over the screen until it flickers on.
struct OpeningDark: View {
    @Environment(\.firstRunOpening) private var opening
    @Environment(\.animationTime) private var fixedTime
    @State private var over = false

    var body: some View {
        if let opening, !over {
            TimelineView(.animation(paused: fixedTime != nil || opening.waiting)) { context in
                let t = opening.time(at: fixedTime ?? context.date.timeIntervalSinceReferenceDate)
                Color.black.opacity(Opening.dark(at: t))
                    .task(id: t >= Opening.end) { if fixedTime == nil, t >= Opening.end { over = true } }
            }
            .allowsHitTesting(false)
        }
    }
}

/// The line of light, over the whole phone: a wide soft glow, the rainbow line and a thin white core.
struct OpeningLine: View {
    let look: PhoneLook
    let size: CGSize
    @Environment(\.firstRunOpening) private var opening
    @Environment(\.animationTime) private var fixedTime
    @State private var over = false

    var body: some View {
        if let opening, !over {
            TimelineView(.animation(paused: fixedTime != nil || opening.waiting)) { context in
                let t = opening.time(at: fixedTime ?? context.date.timeIntervalSinceReferenceDate)
                let drawn = Opening.drawn(at: t), k = look.wheel.width / 308  // the mock's Pro Max wheel
                let line = Opening.path(look).trimmedPath(from: 0, to: drawn)
                let rainbow = LinearGradient(colors: FirstHello.colors,
                                             startPoint: UnitPoint(x: (size.width / 2 - 200 * k) / size.width, y: 0),
                                             endPoint: UnitPoint(x: (size.width / 2 + 200 * k) / size.width, y: 0))
                ZStack {
                    if drawn > 0 {
                        line.stroke(rainbow, style: StrokeStyle(lineWidth: 12 * k, lineCap: .round)).blur(radius: 7 * k).opacity(0.75)
                        line.stroke(rainbow, style: StrokeStyle(lineWidth: 4.5 * k, lineCap: .round))
                        line.stroke(Color.white.opacity(0.8), style: StrokeStyle(lineWidth: 1.4 * k, lineCap: .round))
                    }
                }
                .frame(width: size.width, height: size.height)
                .opacity(Opening.line(at: t))
                .task(id: t >= Opening.end) { if fixedTime == nil, t >= Opening.end { over = true } }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// A wheel label during the opening: hidden until the line passes it, then white with a glow
/// that dies down, back to its color.
struct OpeningLabel<Label: View>: View {
    let zone: ClickWheel.Zone
    let base: Color
    /// The wheel's scale from the mock's 225 unit wheel.
    let unit: CGFloat
    let label: Label
    @Environment(\.firstRunOpening) private var opening
    @Environment(\.animationTime) private var fixedTime
    @State private var over = false

    var body: some View {
        if let opening, !over {
            TimelineView(.animation(paused: fixedTime != nil || opening.waiting)) { context in
                let t = opening.time(at: fixedTime ?? context.date.timeIntervalSinceReferenceDate)
                let dt = t - Opening.labelTime(Opening.share(zone), circle: opening.circle) - (zone == .menu ? 0.03 : 0)
                let light = Opening.label(at: dt)
                label.foregroundStyle(base)
                    .overlay { label.foregroundStyle(Color.white.opacity(light.glow)) }
                    .shadow(color: .white.opacity(light.glow), radius: 0.6 * unit)
                    .shadow(color: .white.opacity(0.9 * light.glow), radius: 2.1 * unit)
                    .shadow(color: .white.opacity(0.5 * light.glow), radius: 5 * unit)
                    .opacity(light.opacity)
                    .task(id: t >= Opening.labelsEnd) { if fixedTime == nil, t >= Opening.labelsEnd { over = true } }
            }
        } else {
            label.foregroundStyle(base)
        }
    }
}

/// First run "Fade in" (log only): the frame times and draw times of each part, one play log
/// line when the part ends: the opening (when it plays), then Hello until its tip shows; and
/// after Allow (PR C) the writing ("music"), the hold and the exit.
@MainActor final class FirstRunFrameRecorder {
    private var phase = "", times: [Double] = [], draws: [Double] = [], done: Set<String> = []

    func frame(clock: Double, t: Double, opens: Bool,
               report: (@MainActor @Sendable (_ phase: String, _ times: [Double], _ draws: [Double]) -> Void)?) {
        let now: String? = opens && clock < Opening.end ? "opening" : t <= FirstHello.glowAt + 0.4 ? "hello" : nil
        frame(phase: now, report: report)
    }

    /// PR C: the phase that shows now (nil: none measured), for the flow's "music", "hold" and
    /// "exit". A phase reports once, when the next one starts.
    func frame(phase now: String?,
               report: (@MainActor @Sendable (_ phase: String, _ times: [Double], _ draws: [Double]) -> Void)?) {
        if now != phase {
            if !phase.isEmpty, !done.contains(phase), let report {
                done.insert(phase)
                report(phase, times, draws)
            }
            (phase, times, draws) = (now ?? "", [], [])
        }
        guard let now, !done.contains(now) else { return }
        times.append(CACurrentMediaTime())
    }

    func draw(_ seconds: Double) {
        guard !phase.isEmpty, !done.contains(phase) else { return }
        draws.append(seconds)
    }
}
