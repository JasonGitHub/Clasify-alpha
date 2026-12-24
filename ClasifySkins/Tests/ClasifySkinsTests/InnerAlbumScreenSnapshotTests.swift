import AppKit
import ClasifyCore
import QuartzCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Skins 1 (#1170): the Duo inner display's album screen, held wide: the strip, the title and the
/// background, at one place of the strip. 3x pictures for the MATCH go to `SNAPSHOT_DIR` as
/// `duo-inner-<what>.png`: the middle album, half way through a swipe, the first and the last
/// album, and an iPhone 17 Pro Max on its side.
@Suite @MainActor struct InnerAlbumScreenSnapshotTests {
    static let duo = CGSize(width: 951, height: 669), side = CGSize(width: 956, height: 440)
    static let scale = 3

    /// Apple Music on the phone with `count` albums, one song each, cover "c<i>" (flat colors).
    static func albums(_ count: Int = 9) -> AppState {
        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.stack = [Frame(screen: .main)]
        let tracks = (0..<count).map { i in
            Track(id: "t\(i)", title: "t\(i)", artist: "a", duration: 100, coverID: "c\(i)",
                  album: Album(id: "applemusic:album:\(i)", name: "Album \(i)", artist: "Artist \(i)"))
        }
        s.library = [Playlist(id: Playlist.libraryID, name: "Library", tracks: tracks)]
        s.loadedTracks = [Playlist.libraryID]
        return s
    }

    static let art = Artwork { PocketSnapshotTests.flatCover($0) }

    /// The screen at `place`, read back; also saved as `duo-inner-<what>.png`.
    func render(_ s: AppState, place: Double, size: CGSize = duo, backdrops: [String: CGImage] = [:],
                art: Artwork = InnerAlbumScreenSnapshotTests.art, fade: InnerFadeMode = .asOne, fold: Double = 0,
                openFade: InnerOpenFade = .asOne, time: Double? = nil, reduceMotion: Bool? = nil,
                loadAge: Double? = nil, _ what: String) throws -> NSBitmapImageRep {
        let view = InnerAlbumFrame(state: s, place: place, size: size, given: backdrops, fadeMode: fade, fold: fold,
                                   openFade: openFade, scrolls: false)
            .environment(\.artwork, art)
            .environment(\.animationTime, time)  // #1252: the roll's clock (nil: at its start)
            .environment(\.reduceMotionOverride, reduceMotion)
            .environment(\.loadEndAge, loadAge)  // #1259: one known frame of the rows' arrival
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(Self.scale)
        let image = try #require(renderer.cgImage, "\(what): no picture")
        #expect(image.width == Int(size.width) * Self.scale && image.height == Int(size.height) * Self.scale, "\(what)")
        let bitmap = NSBitmapImageRep(cgImage: image)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("duo-inner-\(what).png"))
        }
        return bitmap
    }

    /// The color at design point (x, y), 0...255.
    func rgb(_ b: NSBitmapImageRep, _ x: Double, _ y: Double) -> (r: Int, g: Int, b: Int) {
        let c = b.colorAt(x: Int(x * Double(Self.scale)), y: Int(y * Double(Self.scale)))?.usingColorSpace(.sRGB) ?? .clear
        return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }

    /// CLA-402: the saved sRGB bytes at design point (x, y) of a `scale` x picture, as the PNG holds
    /// them. `rgb` converts through `NSColor`, which reads dark grays about 10 higher (122 as 140).
    func raw(_ b: NSBitmapImageRep, _ x: Double, _ y: Double, scale: Int = InnerAlbumScreenSnapshotTests.scale) -> (r: Int, g: Int, b: Int) {
        var p = [Int](repeating: 0, count: max(b.samplesPerPixel, 4))
        b.getPixel(&p, atX: Int(x * Double(scale)), y: Int(y * Double(scale)))
        return (p[0], p[1], p[2])
    }

    /// The brightest gray in a band of rows across the title's place (the cover's width).
    func brightest(_ b: NSBitmapImageRep, top: Double, height: Double, center: Double = 475.5) -> Int {
        var most = 0
        for y in stride(from: top, to: top + height, by: 1) {
            for x in stride(from: center - 170, to: center + 170, by: 1) {
                let c = rgb(b, x, y)
                most = max(most, min(c.r, c.g, c.b))
            }
        }
        return most
    }

    func flat(_ id: String) throws -> (r: Int, g: Int, b: Int) {
        let image = try #require(PocketSnapshotTests.flatCover(id))
        let c = NSBitmapImageRep(cgImage: image).colorAt(x: 32, y: 32)?.usingColorSpace(.sRGB) ?? .clear
        return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }

    func near(_ a: (r: Int, g: Int, b: Int), _ b: (r: Int, g: Int, b: Int), _ by: Int = 10) -> Bool {
        abs(a.r - b.r) <= by && abs(a.g - b.g) <= by && abs(a.b - b.b) <= by
    }

    @Test func theMiddleCoverFacesYouWithItsTitleUnderIt() throws {
        let m = InnerMeasures.duo
        let shot = try render(Self.albums(), place: 4, "middle")
        let middle = rgb(shot, m.center, m.top + m.side / 2), want = try flat("c4")
        #expect(near(middle, want), "middle cover \(middle), want \(want)")
        // The title (white, 27 bold) sits 30 under the cover; the artist line under it.
        let titleTop = m.top + m.side + m.titleGap
        #expect(brightest(shot, top: titleTop, height: m.titleLine) > 200, "no title")
        // The side covers: the first one each side, darker than its own color (20 % black).
        let right = rgb(shot, m.center + m.first, m.top + m.side / 2), five = try flat("c5")
        #expect(right.r < five.r && right.g < five.g, "first right cover \(right), its color \(five)")
    }

    @Test func halfWayThroughASwipeTheTitleIsGone() throws {
        let m = InnerMeasures.duo
        let shot = try render(Self.albums(), place: 4.5, "swipe-half")
        // InnerStripPose.title: the title fades out half way to the next cover.
        #expect(brightest(shot, top: m.top + m.side + m.titleGap, height: m.titleLine) < 120, "title shows half way")
    }

    @Test func theFirstAndTheLastAlbumHaveNoCoverOnTheirOpenSide() throws {
        let m = InnerMeasures.duo, y = m.top + m.side / 2
        let first = try render(Self.albums(), place: 0, "first")
        #expect(near(rgb(first, m.center, y), try flat("c0")), "first album in the middle")
        let leftOfFirst = rgb(first, m.center - m.first, y)
        #expect(max(leftOfFirst.r, leftOfFirst.g, leftOfFirst.b) < 90, "a cover left of the first album \(leftOfFirst)")
        let last = try render(Self.albums(), place: 8, "last")
        #expect(near(rgb(last, m.center, y), try flat("c8")), "last album in the middle")
        let rightOfLast = rgb(last, m.center + m.first, y)
        #expect(max(rightOfLast.r, rightOfLast.g, rightOfLast.b) < 90, "a cover right of the last album \(rightOfLast)")
    }

    @Test func aPhoneOnItsSideUsesTheSideSizes() throws {
        let m = InnerMeasures.side
        let shot = try render(Self.albums(), place: 4, size: Self.side, "side-promax")
        #expect(near(rgb(shot, m.center, m.top + m.side / 2), try flat("c4")), "middle cover")
        // Above the cover is background, not cover (the side top is 28).
        let above = rgb(shot, m.center, m.top - 6)
        #expect(!near(above, try flat("c4"), 30), "cover above its top \(above)")
    }

    /// A many-coloured cover, drawn here (never a real album cover): four color blocks with a
    /// light band, so the cover-coloured background can be judged.
    static func colorfulCover() -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: 256, height: 256, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let blocks: [(CGRect, (CGFloat, CGFloat, CGFloat))] = [
            (CGRect(x: 0, y: 128, width: 128, height: 128), (0.93, 0.27, 0.21)),
            (CGRect(x: 128, y: 128, width: 128, height: 128), (0.98, 0.76, 0.18)),
            (CGRect(x: 0, y: 0, width: 128, height: 128), (0.16, 0.45, 0.86)),
            (CGRect(x: 128, y: 0, width: 128, height: 128), (0.18, 0.68, 0.42)),
        ]
        for (r, (red, green, blue)) in blocks {
            c.setFillColor(CGColor(srgbRed: red, green: green, blue: blue, alpha: 1))
            c.fill(r)
        }
        c.setFillColor(CGColor(srgbRed: 0.95, green: 0.93, blue: 0.88, alpha: 1))
        c.fill(CGRect(x: 0, y: 112, width: 256, height: 32))
        return c.makeImage()
    }

    @Test func aManyColouredMiddleCoverTintsTheBackground() throws {
        let cover = try #require(Self.colorfulCover())
        let picture = try #require(InnerBackdropSource.picture(of: cover)?.image)
        let art = Artwork { $0 == "c4" ? cover : PocketSnapshotTests.flatCover($0) }
        let shot = try render(Self.albums(), place: 4, backdrops: ["applemusic:album:4": picture], art: art, "background-colorful")
        let none = try render(Self.albums(), place: 4, art: art, "background-colorful-none")
        #expect(!near(rgb(none, 40, 40), rgb(shot, 40, 40), 3), "the picture changed nothing")
    }

    /// Every cover casts the mock's shadow (22 down, 50 soft, black 42 %), the turned ones too:
    /// under the cover the background is darker than with no cover at all.
    @Test func everyCoverCastsAShadow() throws {
        let m = InnerMeasures.duo
        let shot = try render(Self.albums(), place: 4, "shadow")
        let bare = try render(Self.albums(0), place: 0, "shadow-none")
        // Under the middle cover (bottom 432, title from 462) and under the first side cover
        // (its bottom about 413 at its center: 180 back).
        for (what, x, y) in [("middle", m.center, 444.0), ("first side", m.center + m.first, 425.0)] {
            let lit = rgb(bare, x, y), shaded = rgb(shot, x, y)
            print("Inner shadow, \(what): \(shaded) over \(lit)")
            #expect(shaded.r + shaded.g + shaded.b <= lit.r + lit.g + lit.b - 24, "no shadow under the \(what) cover: \(shaded) over \(lit)")
        }
    }

    /// Finds where the shadow is lost (CI on 9e66712: the middle cover has its shadow, the first
    /// side cover has none). One shape with a shadow, under three projections; the darkest gray in a
    /// band under the shape. `padded`: the same turn with room for the shadow inside the view.
    @Test func aShadowUnderEachKindOfProjection() throws {
        func under(_ t: ProjectionTransform, pad: CGFloat = 0, _ what: String) throws -> Int {
            let view = RoundedRectangle(cornerRadius: 12).fill(Color.white).frame(width: 100, height: 100)
                .shadow(color: .black.opacity(0.42), radius: 25, y: 22)
                .padding(pad)
                .projectionEffect(t)
                .frame(width: 300, height: 300).background(Color(white: 0.5))
            let renderer = ImageRenderer(content: view)
            renderer.scale = CGFloat(Self.scale)
            let b = NSBitmapImageRep(cgImage: try #require(renderer.cgImage, "\(what)"))
            var darkest = 255
            for y in stride(from: 205.0, to: 225.0, by: 2) {
                for x in stride(from: 110.0, to: 190.0, by: 2) { darkest = min(darkest, rgb(b, x, y).r) }
            }
            print("Inner shadow probe, \(what): darkest \(darkest) under the shape")
            return darkest
        }
        let pose = try #require(InnerStripPose.cover(5, place: 4))
        let flat = try under(ProjectionTransform(CGAffineTransform.identity), "affine")
        let turned = try under(ProjectionTransform(InnerCover.matrix(pose, side: 100)), "turned")
        let padded = try under(ProjectionTransform(InnerCover.matrix(pose, side: 260)), pad: 80, "turned, padded")
        #expect(flat < 120, "affine: \(flat)")
        print("Inner shadow probe: affine \(flat), turned \(turned), turned padded \(padded)")
    }

    /// Designer 2 (MATCH on 7811148): on a phone on its side the finished strip fades as one
    /// picture, by screen place. Where two faded covers overlap, the pixel is the nearer cover
    /// (as drawn with no fade) blended with the background only: no cover shows through another.
    /// `eachLayer`, the way of 7811148, must fail the same check, so the test can see the fault.
    @Test func onItsSideTheStripFadesAsOnePicture() throws {
        let layout = InnerLayout(width: Self.side.width, height: Self.side.height), m = layout.measures
        let s = Self.albums(17)
        let bare = try render(Self.albums(0), place: 0, size: Self.side, "side-fade-none")
        let plain = try render(s, place: 8, size: Self.side, fade: .none, "side-fade-off")
        let one = try render(s, place: 8, size: Self.side, "side-fade-one")
        let each = try render(s, place: 8, size: Self.side, fade: .eachLayer, "side-fade-each")
        // Covers 6 and 7 left of the middle overlap here (centers about 112 and 74), in the fade.
        var worstOne = 0, worstEach = 0
        for x in stride(from: 80.0, through: 110, by: 6) {
            for side in [x, m.width - x] {
                let y = m.top + m.side / 2, a = layout.fade(atX: side)
                let b = rgb(bare, side, y), c = rgb(plain, side, y)
                let want = (r: Int((Double(b.r) + (Double(c.r) - Double(b.r)) * a).rounded()),
                            g: Int((Double(b.g) + (Double(c.g) - Double(b.g)) * a).rounded()),
                            b: Int((Double(b.b) + (Double(c.b) - Double(b.b)) * a).rounded()))
                func off(_ p: (r: Int, g: Int, b: Int)) -> Int { max(abs(p.r - want.r), abs(p.g - want.g), abs(p.b - want.b)) }
                worstOne = max(worstOne, off(rgb(one, side, y)))
                worstEach = max(worstEach, off(rgb(each, side, y)))
            }
        }
        print("Inner side fade: as one picture off by \(worstOne), each layer off by \(worstEach)")
        #expect(worstOne <= 4, "the strip does not fade as one picture: \(worstOne)")
        #expect(worstEach > 4, "the test cannot see covers showing through: \(worstEach)")
    }

    /// A phone on its side half way through a swipe, for the MATCH.
    @Test func onItsSideHalfWayThroughASwipe() throws {
        let m = InnerMeasures.side
        let shot = try render(Self.albums(17), place: 7.5, size: Self.side, "side-promax-17-swipe-half")
        #expect(brightest(shot, top: m.top + m.side + m.titleGap, height: m.titleLine, center: m.center) < 120, "title shows half way")
    }

    /// 17 albums at place 8: all 8 side covers on each side, so the picture shows the fade at
    /// both ends (9 albums give only 4 each side, all inside the fade's full part).
    @Test func aPhoneOnItsSideShowsTheFadeWithEightCoversEachSide() throws {
        let m = InnerMeasures.side
        let layout = InnerLayout(width: Self.side.width, height: Self.side.height)
        let shown = layout.covers(count: 17, place: 8)
        #expect(shown.count > 9, "side covers past the fourth: \(shown.count) drawn")
        let shot = try render(Self.albums(17), place: 8, size: Self.side, "side-promax-17")
        // The strip is in name order ("Album 10" before "Album 2"): the cover at place 8.
        let middle = Self.albums(17).coverFlowAlbums[8].id.replacingOccurrences(of: "applemusic:album:", with: "c")
        #expect(near(rgb(shot, m.center, m.top + m.side / 2), try flat(middle)), "middle cover \(middle)")
    }

    @Test func theBackgroundIsTheMiddleAlbumsPicture() throws {
        let cover = try #require(PocketSnapshotTests.flatCover("c4"))
        let picture = try #require(InnerBackdropSource.picture(of: cover)?.image)
        #expect(picture.width == InnerBackdrop.width && picture.height == InnerBackdrop.height)
        let none = try render(Self.albums(), place: 4, "background-none")
        let made = try render(Self.albums(), place: 4, backdrops: ["applemusic:album:4": picture], "background")
        // Above the covers (top 92): the neutral dark with no picture; the cover's tint with one.
        let plain = rgb(none, 40, 40), tinted = rgb(made, 40, 40)
        #expect(!near(plain, tinted, 3), "the picture changed nothing: \(plain) \(tinted)")
    }

    @Test func onAPhoneOnItsSideTheStripFadesAtBothSides() throws {
        let layout = InnerLayout(width: Self.side.width, height: Self.side.height)
        let view = Color.white.frame(width: Self.side.width, height: Self.side.height).innerFade(layout).background(Color.black)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let shot = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        func gray(_ x: Double) -> Double { (shot.colorAt(x: Int(x), y: 200)?.usingColorSpace(.sRGB)?.redComponent).map(Double.init) ?? -1 }
        for x in [10.0, 40, 478, 916, 946] {
            let want = layout.fade(atX: x)
            #expect(abs(gray(x) - want) < 0.06, "x \(x): \(gray(x)), want \(want)")
        }
        #expect(gray(100) > 0.1 && gray(100) < 0.9, "no ramp at x 100: \(gray(100))")
        // The Duo has no fade: white to the edge.
        let duo = InnerLayout(width: Self.duo.width, height: Self.duo.height)
        let plain = ImageRenderer(content: Color.white.frame(width: Self.duo.width, height: Self.duo.height).innerFade(duo))
        let edge = NSBitmapImageRep(cgImage: try #require(plain.cgImage)).colorAt(x: 1, y: 300)?.usingColorSpace(.sRGB)
        #expect((edge?.redComponent ?? 0) > 0.95)
    }

    @Test func theGlidesFramesEndWhenItRests() {
        let glide = CoverFlowSpring(at: 3, target: 4, now: 100, response: InnerStripPhysics.glideResponse)
        let end = InnerAlbumScreen.restTime(glide)
        #expect(glide.rests(at: end) && !glide.rests(at: end - 1.0 / 60), "rest at \(end)")
        #expect(end > 100.2 && end < 103, "rest at \(end)")
        let start = Date(timeIntervalSinceReferenceDate: 100)
        let frames = InnerGlideSchedule(until: Date(timeIntervalSinceReferenceDate: end)).entries(from: start, mode: .normal)
        #expect(frames.first == start && frames.last! >= Date(timeIntervalSinceReferenceDate: end) && frames.count < 700)
        // A glide at rest, or none: one frame, then no more.
        #expect(InnerGlideSchedule(until: nil).entries(from: start, mode: .normal) == [start])
        #expect(InnerGlideSchedule(until: start).entries(from: start, mode: .normal) == [start])
    }

    @Test func theBackgroundCacheKeepsTwelveAndNeverTheDrawnOnes() throws {
        let picture = try #require(PocketSnapshotTests.flatCover("c1"))
        let cache = InnerBackdropCache()
        for i in 0..<16 { cache.add(picture, for: "a\(i)", keeping: ["a\(i)", "a0"]) }
        // a0 stays while it is drawn; the oldest others go first (#1247: 12, about 0.5 MB).
        #expect(InnerBackground.kept == 12)
        #expect(Set(cache.made.keys) == Set(["a0"] + (5..<16).map { "a\($0)" }))
        #expect(cache.made.count == InnerBackground.kept)
    }
}
