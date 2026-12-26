import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-408: the metal builds' black screen border (body-build-spec.md: pure black, 5 points
/// outside the screen, 11 point corners), and the first run's opening on a metal shell (black,
/// then on with the screen). The shell here is plain white, so these tests do not need the metal.
@Suite @MainActor struct BlackBorderTests {
    static let field = CGSize(width: 120, height: 100), screen = CGRect(x: 20, y: 20, width: 80, height: 60)
    static let scale = 4

    /// Draws `view` on the field, at `time` of an opening that started at 100 (nil: no opening).
    func render(_ view: some View, at time: Double? = nil) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view
            .environment(\.firstRunOpening, time == nil ? nil : FirstRunOpening(from: 100))
            .environment(\.animationTime, 100 + (time ?? 0))
            .frame(width: Self.field.width, height: Self.field.height, alignment: .topLeading))
        renderer.scale = CGFloat(Self.scale)
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    /// The mean of r, g and b (0-255) at a point.
    func level(_ b: NSBitmapImageRep, _ x: CGFloat, _ y: CGFloat) throws -> Int {
        let c = try #require(b.colorAt(x: Int(x * CGFloat(Self.scale)), y: Int(y * CGFloat(Self.scale)))?.usingColorSpace(.sRGB))
        return Int(((c.redComponent + c.greenComponent + c.blueComponent) / 3 * 255).rounded())
    }

    @Test func theBlackBorderIs5PointsOnEverySideWith11PointCorners() throws {
        let shot = try render(ZStack(alignment: .topLeading) {
            Color.white
            PhoneBezel(screen: Self.screen, border: .black)
        })
        let s = Self.screen
        // 4.6 points out is pure black, 5.4 points out is the shell, on each side.
        for (out, want) in [(CGFloat(4.6), 0), (5.4, 255)] {
            let sides = [try level(shot, s.minX - out, s.midY), try level(shot, s.maxX + out, s.midY),
                         try level(shot, s.midX, s.minY - out), try level(shot, s.midX, s.maxY + out)]
            #expect(sides == [want, want, want, want], "left, right, top, bottom, \(out) points out")
        }
        // An 11 point corner crosses the diagonal 3.22 points in from the border's corner (8 point:
        // 2.34, 14 point: 4.10).
        let edge = s.insetBy(dx: -5, dy: -5)
        for (into, want) in [(CGFloat(2.75), 255), (3.75, 0)] {
            let corners = [try level(shot, edge.minX + into, edge.minY + into), try level(shot, edge.maxX - into, edge.maxY - into)]
            #expect(corners == [want, want], "top left, bottom right, \(into) points in")
        }
    }

    /// The black border does not move the screen: inside its rectangle a metal build and Invisible
    /// are the same pixels, on every phone.
    @Test func theScreenIsTheSameUnderEveryBorder() throws {
        let tests = PocketSnapshotTests()
        for phone in PocketSnapshotTests.phones {
            var s = tests.phoneLibrary()
            s.bodyBuildTest = true
            let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
            let shots = try [BodyBuild.invisible, .silver].map { (build: BodyBuild) -> [UInt8] in
                s.bodyBuild = build
                let shot = try tests.renderDark(s, phone, "build-border-\(build.rawValue)", artwork: .none).bitmap
                let image = try #require(shot.cgImage)
                // Whole pixels inside the screen, clear of its rounded corners.
                let k = CGFloat(PocketSnapshotTests.Snapshot.scale), r = look.screen.insetBy(dx: 7, dy: 7)
                let cut = CGRect(x: (r.minX * k).rounded(), y: (r.minY * k).rounded(), width: (r.width * k).rounded(), height: (r.height * k).rounded())
                let part = try #require(image.cropping(to: cut))
                return try #require(K3DRimTests.rgba(part, part.width, part.height))
            }
            #expect(shots[0] == shots[1], "\(phone.name)")
        }
    }

    /// The metal is black until the screen starts to come on, then takes the same share of its
    /// light as the screen (`Opening.cover`), and is whole at the end. The black shell has no cover.
    @Test func aMetalShellComesOnWithTheScreen() throws {
        for t in [0, 0.8, 1.5, 1.7, 1.85, 2.0, 2.15, Opening.end] {
            let metal = try level(render(Color.white.modifier(OpeningShell(shell: .silver)), at: t), 10, 10)
            let want = try level(render(ZStack { Color.white; Color.black.opacity(Opening.cover(at: t)) }), 10, 10)
            #expect(abs(metal - want) <= 1, "at \(t) s")
            if t <= 1.5 { #expect(metal == 0, "at \(t) s") }
            if t >= 2.15 { #expect(metal == 255, "at \(t) s") }
            let black = try level(render(Color.white.modifier(OpeningShell(shell: .black)), at: t), 10, 10)
            #expect(black == 255, "no cover on the black shell, at \(t) s")
        }
        let after = try level(render(Color.white.modifier(OpeningShell(shell: .silver))), 10, 10)
        #expect(after == 255, "no opening")
    }

    /// The border stays pure black in every frame while the metal comes on. The built frame keeps
    /// its own fade.
    @Test func theBlackBorderNeverLetsTheMetalThrough() throws {
        #expect(OpeningPart.Part.frame(.built) == .screen && OpeningPart.Part.frame(.black) == .blackBorder)
        for frame in 0...60 {
            let t = 1.4 + Double(frame) / 60
            let shot = try render(ZStack(alignment: .topLeading) {
                Color.white.modifier(OpeningShell(shell: .silver))
                PhoneBezel(screen: Self.screen, border: .black).modifier(OpeningPart(part: .frame(.black)))
            }, at: t)
            let border = try level(shot, Self.screen.minX - 2.5, Self.screen.midY)
            #expect(border == 0, "at \(t) s")
        }
    }

    /// The whole phone's first run on each metal build: the shell is black before the screen comes
    /// on. The frames are for Designer 2's look: `first-run-pro-max-<build>-<time>s@3x.png`.
    @Test func theFirstRunOpensBlackOnAMetalShell() throws {
        try AppState.$firstRunFadeOn.withValue(true) {
            let tests = FirstHelloSnapshotTests()
            var s = tests.hello()
            s.bodyBuildTest = true
            for build in [BodyBuild.graphite, .silver, .silverBlack] {
                s.bodyBuild = build
                #expect(s.shownBuild == build && s.helloOpens)
                for t in [0.05, 0.6, 1.2, 1.5, 1.7, 1.85, 2.0, 2.2, 5.4] {
                    let name = "\(build.rawValue.lowercased().replacingOccurrences(of: " ", with: "-"))-\(String(format: "%.2f", t))s"
                    let shot = try tests.render(s, at: 100 + t, scale: 3, name)
                    guard t <= 1.5 else { continue }
                    // The phone's bottom corners, far from the line of light.
                    for x in [CGFloat(6), 434] {
                        let c = tests.rgb(shot, x, 940, 3)
                        #expect(max(c.r, c.g, c.b) <= 1, "\(name) at \(x)")
                    }
                }
            }
        }
    }
}
