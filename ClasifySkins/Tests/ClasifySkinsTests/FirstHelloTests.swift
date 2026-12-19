import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// iPhone first run "Fade in", PR B (mock 26, `mock-26-app.js`): the opening (`intro()` with
/// `IV=2`: one line of light draws the wheel, then the screen) and the one-write Hello (`hello()`
/// in mode N: the silk, the hand's speed, the camera, the glint, the glow and the tip).
@Suite struct FirstHelloTests {
    func close(_ a: Double, _ b: Double, _ e: Double = 0.001) -> Bool { abs(a - b) < e }

    /// First run 120: the core's request times match the skin's. The opening is as long, and the
    /// 120 Hz part of Hello lasts past the camera's rest (4.0 s) and the "hello" log phase.
    @Test func theFastPartCoversHellosMoves() {
        #expect(FirstRunFlow.opening == FirstHello.opening)
        #expect(FirstRunFlow.helloFast >= 4.0)
        #expect(FirstRunFlow.helloFast >= FirstHello.glowAt + 0.4)
        let rest = FirstHello.camera(at: 4.0, screenHeight: 284.5)
        let later = FirstHello.camera(at: FirstRunFlow.helloFast, screenHeight: 284.5)
        #expect(abs(rest.scale - later.scale) < 1e-9)
    }

    @Test func theHandStartsAndEndsAndNeverGoesBack() {
        #expect(FirstHello.hand(0) == 0 && FirstHello.hand(-1) == 0 && FirstHello.hand(1) == 1 && FirstHello.hand(2) == 1)
        var last = 0.0
        for i in 1...200 {
            let w = FirstHello.hand(Double(i) / 200)
            #expect(w >= last)
            last = w
        }
        // The hand is slower in the tight turns: it is not the plain time.
        // (v2: with the joined h and e the hand is near the plain time at 0.5, so look at all of it.)
        var most = 0.0
        for step in 1..<100 {
            let u = Double(step) / 100
            most = max(most, abs(FirstHello.hand(u) - u))
        }
        #expect(most > 0.02)
    }

    @Test func theWordWritesOnceIn2_3sThenGlowsAndTheTipShows() {
        #expect(FirstHello.written(at: 0.2) == 0 && FirstHello.written(at: 2.5) == 1 && FirstHello.written(at: 30) == 1)
        #expect(close(FirstHello.glowAt, 3.0))
        #expect(FirstHello.tip(at: 3.0) == 0 && close(FirstHello.tip(at: 3.2), 0.5) && close(FirstHello.tip(at: 3.4), 1))
        // The silk is already faint at the start and whole by 1 s.
        #expect(close(FirstHello.silk(at: -0.4), 0) && FirstHello.silk(at: 0) > 0.1 && FirstHello.silk(at: 1) == 1)
    }

    /// The drop of light runs once along the word, 0.1 s after the writing, in 1.1 s.
    @Test func theGlintRunsOnceAfterTheWriting() {
        #expect(FirstHello.glint(at: 2.5) == nil && FirstHello.glint(at: 2.6) == nil && FirstHello.glint(at: 3.8) == nil)
        let middle = FirstHello.glint(at: 2.6 + 1.1 / 2)
        #expect(middle.map { close($0.lowerBound, 0.5) && close($0.upperBound, 0.55) } == true)
    }

    /// The opening's times: the line draws from 0.1 to 1.65 s and fades from 1.6 s; the screen
    /// comes from 1.5 s and fades on from 1.55 s to 2.15 s with no blink; Hello starts at 1.75 s.
    @Test func theOpeningDrawsTheLineThenTheScreenFadesOn() {
        #expect(close(Opening.drawn(at: 0.1), 0) && close(Opening.drawn(at: 1.65), 1))
        #expect(Opening.line(at: 1.6) == 1 && close(Opening.line(at: 2.05), 0))
        #expect(Opening.screen(at: 1.5) == 0 && close(Opening.screen(at: 1.85), 1))
        #expect(Opening.dark(at: 1.55) == 1 && close(Opening.dark(at: 1.85), 0.5) && Opening.dark(at: 2.15) == 0)
        let darks = stride(from: 1.3, through: 2.4, by: 1.0 / 60).map { Opening.dark(at: $0) }
        #expect(zip(darks, darks.dropFirst()).allSatisfy { $1 <= $0 })  // only lighter, no blink
        #expect(Opening.dark(at: Opening.end) == 0)
        for t in stride(from: 1.3, through: 2.4, by: 1.0 / 60) {  // one black: the screen x (1 - dark) shows
            #expect(close(1 - Opening.cover(at: t), Opening.screen(at: t) * (1 - Opening.dark(at: t))))
        }
        #expect(Opening.cover(at: 1.5) == 1 && Opening.cover(at: Opening.end) == 0)
        #expect(FirstHello.opening == 1.75 && Opening.end <= FirstHello.opening + 0.5)
        // The wheel shows as the line closes its circle.
        #expect(Opening.wheel(drawn: 0.3, circle: 0.4) == 0 && close(Opening.wheel(drawn: 0.4 * 1.12, circle: 0.4), 1))
    }

    /// The wheel labels light up as the line passes them: Next, Play, Previous, then MENU.
    @Test func theLabelsLightInTheLinesOrder() {
        let c = 0.3755  // the Pro Max's circle part of the line
        let next = Opening.labelTime(0.25, circle: c), play = Opening.labelTime(0.5, circle: c)
        let prev = Opening.labelTime(0.75, circle: c), menu = Opening.labelTime(0.97, circle: c)
        #expect(next < play && play < prev && prev < menu && menu < 1.65)
        #expect(Opening.label(at: -0.01).opacity == 0 && Opening.label(at: 0.2).glow == 1 && Opening.label(at: 0.2).opacity == 1)
        #expect(Opening.label(at: 3).glow < 0.02)
    }

    /// The line: the wheel's circle from its top, clockwise, then up to the screen's frame and
    /// around it. The Pro Max's is the mock's `ip` path, 2,576.7 points long.
    @Test func theLineIsTheMocksPathOnTheProMax() {
        let look = PhoneLook(size: CGSize(width: 440, height: 956), safe: EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0),
                             screenHeight: 284.5)
        let lengths = Opening.lengths(look)
        #expect(close(lengths.circle, 2 * .pi * 154, 0.5))
        #expect(close(lengths.total, 2576.7, 3))
    }
}

/// PR B's pictures for Designer 2's MATCH: the Pro Max at 1x and 3x, at the opening's end and at
/// the end of Hello (glow and tip). `SNAPSHOT_DIR`: `first-run-pro-max-<phase>@<n>x.png`.
@Suite @MainActor struct FirstHelloSnapshotTests {
    static let proMax = CGSize(width: 440, height: 956)
    static let safe = EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)

    /// A first launch on Hello with the look on: the device arrives at 100.
    func hello() -> AppState {
        var s = AppState(platform: .phone)
        s.service = .appleMusic
        s.arrived = false
        s.stack = [Frame(screen: .hello)]
        _ = reduce(&s, .arrived, Dependencies(now: { 100 }, random: { _ in 0 }))
        return s
    }

    func render(_ state: AppState, at time: Double, scale: Int, _ name: String) throws -> NSBitmapImageRep {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, Self.safe)
            .environment(\.animationTime, time)
            .frame(width: Self.proMax.width, height: Self.proMax.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = CGFloat(scale)
        let image = try #require(renderer.cgImage)
        #expect(image.width == Int(Self.proMax.width) * scale)
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("first-run-pro-max-\(name)@\(scale)x.png"))
        }
        return bitmap
    }

    func rgb(_ b: NSBitmapImageRep, _ x: CGFloat, _ y: CGFloat, _ scale: Int) -> (r: Int, g: Int, b: Int) {
        let c = b.colorAt(x: Int(x) * scale, y: Int(y) * scale)?.usingColorSpace(.sRGB) ?? .clear
        return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }

    /// The look is off until PR C: the test turns it on for its own task.
    @Test func theOpeningAndHelloAtProMaxSize() throws {
        try AppState.$firstRunFadeOn.withValue(true) { try openingAndHello() }
    }

    func openingAndHello() throws {
        let s = hello()
        #expect(s.helloOpens && s.helloAt == 100)
        let look = PhoneLook(size: Self.proMax, safe: Self.safe, screenHeight: PocketMeasures.phone.screenHeight)
        for scale in [1, 3] {
            // Before the line: all black.
            let start = try render(s, at: 100.05, scale: scale, "opening-start")
            let mid = rgb(start, look.screen.midX, look.screen.midY, scale)
            #expect(max(mid.r, mid.g, mid.b) < 8)
            // Phase 1 end: the screen is on, dark, and the wheel is there.
            let one = try render(s, at: 100 + Opening.end, scale: scale, "opening-end")
            let screen = rgb(one, look.screen.midX, look.screen.maxY - 6, scale)
            #expect(max(screen.r, screen.g, screen.b) < 60 && max(screen.r, screen.g, screen.b) > 2)
            let ring = rgb(one, look.wheel.midX, look.wheel.minY + 8, scale)
            #expect(max(ring.r, ring.g, ring.b) > 20)
            // Phase 2 end: the word written, the glow and the tip.
            _ = try render(s, at: 100 + FirstHello.opening + FirstHello.glowAt + 0.6, scale: scale, "hello-end")
        }
    }

    /// No blink (Jason's build OK 11:54 JST 12-19, mock chip 9): from 1.3 to 2.4 s the screen
    /// only gets brighter, frame by frame at 60 fps (it went bright, dark, bright, dark). The
    /// frames are the film for Designer 2's MATCH: `first-run-no-blink-<frame>@<n>x.png`, frame
    /// 0 = 1.3 s, and `first-run-no-blink-brightness@<n>x.txt`.
    @Test func theScreenOnlyGetsBrighterAsItComesOn() throws {
        try AppState.$firstRunFadeOn.withValue(true) { try screenComesOn() }
    }

    /// CTO 03:34 UTC 12-19 (Designer 2 measured mock chip 9): the centre half of the screen (inset
    /// 25 %) must be Hello faded by `Opening.screen` x (1 - `Opening.dark`) at every frame, within 1
    /// level: the same frame of Hello alone, in the same place, under one black of `Opening.cover`
    /// (`fadedHello`). It rises at every frame where that share rises (no flat step), and the
    /// whole screen never dips 1 level under its highest so far. The whole screen and the band by
    /// the frame (outside an inset of 40 points) are printed, for Designer 2's look at the mock's.
    func screenComesOn() throws {
        let s = hello()
        let look = PhoneLook(size: Self.proMax, safe: Self.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let whole = look.screen.insetBy(dx: 6, dy: 6)  // clear of the line round the frame
        let centre = look.screen.insetBy(dx: look.screen.width / 4, dy: look.screen.height / 4)
        let inner = look.screen.insetBy(dx: 40, dy: 40)  // the band by the frame = whole minus this
        for scale in [1, 3] {
            var means: [Double] = [], wholes: [Double] = [], shares: [Double] = []
            var lines = ["time  centre-half  expected  whole-screen  edge-band"]
            for frame in 0...66 {
                let t = 1.3 + Double(frame) / 60
                let shot = try render(s, at: 100 + t, scale: scale, String(format: "no-blink-%02d", frame))
                let expected = meanBrightness(try fadedHello(s, look: look, at: 100 + t, scale: scale), in: centre, scale)
                let mid = meanBrightness(shot, in: centre, scale), all = meanBrightness(shot, in: whole, scale)
                means.append(mid); wholes.append(all); shares.append(1 - Opening.cover(at: t))
                lines.append(String(format: "%.3f s  %.2f  %.2f  %.2f  %.2f", t, mid, expected, all,
                                    meanBrightness(shot, in: whole, outside: inner, scale)))
                #expect(abs(mid - expected) <= 1, "the screen is not Hello faded as the formula at \(lines[frame + 1])")
            }
            print("no blink @\(scale)x\n" + lines.joined(separator: "\n"))
            if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
                try lines.joined(separator: "\n").write(toFile: dir + "/first-run-no-blink-brightness@\(scale)x.txt",
                                                        atomically: true, encoding: .utf8)
            }
            var highest = wholes[0]
            for i in 1..<means.count {
                if shares[i] > shares[i - 1] + 0.01 {
                    #expect(means[i] > means[i - 1] + 0.1, "a flat step at \(lines[i + 1]) (was \(lines[i]))")
                }
                #expect(means[i] >= means[i - 1] - 0.05, "the screen got darker at \(lines[i + 1]) (was \(lines[i]))")
                #expect(wholes[i] > highest - 1, "the whole screen dipped at \(lines[i + 1])")
                highest = max(highest, wholes[i])
            }
            #expect(means.last ?? 0 > (means.first ?? 0) + 1)  // it does come on
        }
    }

    /// Hello alone at `time`, where the phone draws its screen, under one black of
    /// `Opening.cover`: what the formula says the screen shows.
    func fadedHello(_ s: AppState, look: PhoneLook, at time: Double, scale: Int) throws -> NSBitmapImageRep {
        let t = time - s.helloAt
        let view = ZStack(alignment: .topLeading) {
            Color.black
            FirstHelloView(helloAt: s.helloAt, waiting: !s.arrived, opens: s.helloOpens)
                .frame(width: Pocket.screenWidth, height: PocketMeasures.phone.screenHeight, alignment: .topLeading)
                .scaleEffect(look.scale, anchor: .topLeading)
                .frame(width: look.screen.width, height: look.screen.height, alignment: .topLeading)
                .overlay { Color.black.opacity(Opening.cover(at: t)) }
                .offset(x: look.screen.minX, y: look.screen.minY)
        }
        .environment(\.pocketMeasures, PocketMeasures.phone)
        .environment(\.animationTime, time)
        .frame(width: Self.proMax.width, height: Self.proMax.height, alignment: .topLeading)
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(scale)
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    /// The mean of r, g and b (0-255) over `rect`, every 2 points. Points inside `outside` are left out.
    func meanBrightness(_ b: NSBitmapImageRep, in rect: CGRect, outside: CGRect = .null, _ scale: Int) -> Double {
        var sum = 0.0, n = 0.0
        for y in stride(from: rect.minY + 1, to: rect.maxY, by: 2) {
            for x in stride(from: rect.minX + 1, to: rect.maxX, by: 2) where !outside.contains(CGPoint(x: x, y: y)) {
                let c = rgb(b, x, y, scale)
                sum += Double(c.r + c.g + c.b) / 3
                n += 1
            }
        }
        return n > 0 ? sum / n : 0
    }
}
