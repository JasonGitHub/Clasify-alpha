import Foundation
import Testing
@testable import ClasifyCore

/// CLA-445: the metal shells' drawing, with simple numbers. The Mac's own numbers and drawing are
/// compared in the skins' `ShellLightSnapshotTests`.
@Suite struct ShellLightTests {
    static func grey(_ at: Double, _ tone: Double, _ opacity: Double = 1) -> ShellPaint.Stop {
        .init(at: at, red: tone, green: tone, blue: tone, opacity: opacity)
    }
    /// A flat body with nothing over it, and a 2 by 2 pixel grain tile of 1 point with no opacity.
    static func flat(_ tone: Double) -> ShellPaint {
        ShellPaint(tone: [grey(0, tone), grey(1, tone)], side: [grey(0, 0, 0)], line: [grey(0, 0, 0)],
                   edge: 0, tile: [UInt8](repeating: 0, count: 16), tilePoints: 1, grain: 0)
    }
    static func light(_ paint: ShellPaint, corners: ScreenCorners = ScreenCorners(0), scale: Double = 2) -> ShellLight {
        ShellLight(paint, width: 200, height: 400, scale: scale, corners: corners)
    }
    static func near(_ a: Float, _ b: Double) -> Bool { abs(Double(a) - b) < 0.01 }

    /// Each layer's gradient has straight lines between its stops, and the black ones darken.
    @Test func theLayersFollowTheirStops() {
        var paint = Self.flat(0)
        paint.tone = [.init(at: 0, red: 1, green: 0.5, blue: 0, opacity: 1), .init(at: 0.5, red: 0, green: 0.5, blue: 1, opacity: 1)]
        paint.side = [Self.grey(0.5, 0, 0), Self.grey(1, 0, 0.4)]
        paint.line = [Self.grey(0, 0, 0.5), Self.grey(0.25, 0, 0)]
        let light = Self.light(paint)
        // Row 199.5 of 400: at 0.49875 of the height. Column 0: no side shade. Row 0: half as light.
        // The sums stand alone, with their type: the Mac's compiler gives up on them inside `#expect`.
        let (tone, side, line): (Double, Double, Double) = (1 - 0.49875 / 0.5, (150.5 / 200 - 0.5) / 0.5, 0.00125 / 0.25)
        let (red, blue, green): (Double, Double, Double) = (255 * tone, 255 * (1 - 0.4 * side), 127.5 * (0.5 + 0.5 * line))
        #expect(Self.near(light.color(0, 199).x, red) && Self.near(light.color(0, 199).y, 127.5))
        #expect(Self.near(light.color(0, 399).z, 255) && Self.near(light.color(0, 399).x, 0), "flat after the last stop")
        #expect(Self.near(light.color(150, 300).z, blue))
        #expect(Self.near(light.color(0, 0).y, green))
    }

    /// The edge line is 1 point wide on every side, square on an SE, and follows a round corner.
    @Test func theEdgeLineIsOnePointAndFollowsTheCorner() {
        var paint = Self.flat(0.4)
        paint.edge = 0.2
        let (dark, full) = (0.8 * 102, 102.0)
        let square = Self.light(paint)
        for (x, y) in [(1, 200), (198, 200), (100, 1), (100, 398), (1, 1), (198, 398)] { #expect(Self.near(square.color(x, y).x, dark), "\(x),\(y)") }
        for (x, y) in [(2, 200), (197, 200), (100, 2), (100, 397), (2, 2), (197, 397)] { #expect(Self.near(square.color(x, y).x, full), "\(x),\(y)") }
        // 40 pixels of radius on the right only. On its diagonal the line ends 2 + 38 x .2929 = 13.1 pixels in.
        let duo = Self.light(paint, corners: ScreenCorners(left: 0, right: 20))
        for (x, y) in [(2, 2), (2, 397), (185, 14), (185, 385), (197, 200)] { #expect(Self.near(duo.color(x, y).x, full), "\(x),\(y)") }
        for (x, y) in [(1, 1), (188, 11), (188, 388), (198, 200)] { #expect(Self.near(duo.color(x, y).x, dark), "\(x),\(y)") }
    }

    /// The grain is CSS `overlay`, starts inside the edge line, keeps its size and repeats.
    @Test func theGrainIsAnOverlayThatRepeats() {
        // One white, half opaque pixel in a clear tile of 2 by 2 pixels.
        func grained(_ tone: Double) -> ShellPaint {
            var paint = Self.flat(tone)
            paint.tile.replaceSubrange(0..<4, with: [128, 128, 128, 128])
            paint.grain = 0.5
            return paint
        }
        let o = 0.5 * 128 / 255
        for (tone, over) in [(0.2, 0.4), (0.8, 1.0)] {  // white over: 2a, and 1 - 2(1 - a)(1 - 1)
            let light = Self.light(grained(tone))
            #expect(Self.near(light.color(2, 2).x, 255 * (tone * (1 - o) + over * o)))
            #expect(light.color(2, 2) == light.color(100, 200) && light.color(2, 2) == light.color(4, 2))
            #expect(Self.near(light.color(3, 2).x, 255 * tone) && Self.near(light.color(2, 3).x, 255 * tone))
            #expect(Self.near(light.color(0, 0).x, 255 * tone), "none on the edge line")
        }
        // At 3 pixels a point the tile is 3 pixels wide.
        let three = Self.light(grained(0.2), scale: 3)
        #expect(three.color(3, 3) == three.color(6, 3) && three.color(3, 3) == three.color(3, 9))
        #expect(three.color(3, 3).x > three.color(5, 5).x)
    }

    /// The picture is the colors, rounded, in the order blue, green, red, and opaque.
    @Test func thePictureIsTheColors() {
        var paint = Self.flat(0)
        paint.tone = [.init(at: 0, red: 1, green: 0.6, blue: 0.2, opacity: 1), .init(at: 1, red: 0.3, green: 0.2, blue: 0.1, opacity: 1)]
        paint.edge = 0.2
        let light = Self.light(paint, corners: ScreenCorners(30)), data = light.pixels()
        #expect(data.count == 200 * 400 * 4)
        for (x, y) in [(0, 0), (20, 20), (100, 77), (199, 399)] {
            let i = (y * 200 + x) * 4, c = light.color(x, y)
            #expect([data[i], data[i + 1], data[i + 2], data[i + 3]] == [UInt8(c.z.rounded()), UInt8(c.y.rounded()), UInt8(c.x.rounded()), 255])
        }
    }

    @Test func eachPhonesCorners() {
        func corner(_ w: Double, _ h: Double, _ scale: Double = 3) -> ScreenCorners { .of(width: w, height: h, scale: scale) }
        #expect(corner(375, 667, 2) == ScreenCorners(0) && corner(414, 736) == ScreenCorners(0))
        #expect(corner(375, 812) == ScreenCorners(44))
        #expect(corner(414, 896, 2) == ScreenCorners(41.5) && corner(414, 896) == ScreenCorners(39))
        #expect(corner(390, 844) == ScreenCorners(47.33) && corner(428, 926) == ScreenCorners(53.33))
        #expect(corner(393, 852) == ScreenCorners(55) && corner(430, 932) == ScreenCorners(55))
        for (w, h) in [(402.0, 874.0), (420, 912), (440, 956)] { #expect(corner(w, h) == ScreenCorners(62)) }
        #expect(corner(466, 678) == ScreenCorners(left: 8, right: 59))
        #expect(corner(500, 1100) == .unknown)
    }

    @Test func onlyTheShownShellStays() {
        var keep = ShellKeep()
        #expect(keep.step(used: nil, choosing: false) == .init(), "the black shell draws nothing")
        #expect(keep.step(used: nil, choosing: true) == .init(draw: [.graphite, .silver]))
        #expect(keep.step(used: nil, choosing: true) == .init())
        #expect(keep.memoryWarning() == .init(drop: [.graphite, .silver]))
        #expect(keep.step(used: .silver, choosing: true) == .init(draw: [.silver]), "both are there: a drawn one costs nothing")
        #expect(keep.memoryWarning() == .init(drop: [.graphite]))
        #expect(keep.step(used: .silver, choosing: true) == .init(), "a warning's drop does not come back at the next beat")
        #expect(keep.step(used: .silver, choosing: false) == .init(draw: [.silver], drop: [.graphite]))
        #expect(keep.step(used: nil, choosing: false) == .init(drop: [.graphite, .silver]))
    }
}
