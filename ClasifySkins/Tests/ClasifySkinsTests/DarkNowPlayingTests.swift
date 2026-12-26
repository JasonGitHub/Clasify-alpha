import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Pixels to a point in the pictures that the tests read.
private let drawScale = 4

/// Dark Mode on Now Playing, its bars and sliders, Brightness, the empty cover and the loading
/// shapes (Designer 3's dark-mode-build-spec.md). The palette test pins the numbers; the others
/// read drawn pixels, so a view that keeps a built color fails.
@Suite(.serialized) @MainActor struct DarkNowPlayingTests {
    /// A picture's pixels in sRGB, read by place in points.
    struct Pixels {
        let bytes: [UInt8], width: Int, height: Int

        func at(_ x: CGFloat, _ y: CGFloat) -> [Int] { pixel(Int(x * CGFloat(drawScale)), Int(y * CGFloat(drawScale))) }

        func pixel(_ x: Int, _ y: Int) -> [Int] {
            let i = (min(max(y, 0), height - 1) * width + min(max(x, 0), width - 1)) * 4
            return bytes[i..<(i + 3)].map(Int.init)
        }

        /// Every pixel in a box of points.
        func all(_ box: CGRect) -> [[Int]] {
            let s = CGFloat(drawScale)
            return (Int(box.minY * s)..<Int(box.maxY * s)).flatMap { y in
                (Int(box.minX * s)..<Int(box.maxX * s)).map { x in pixel(x, y) }
            }
        }

        /// The lightest pixel in a box: on dark glass, the full ink of a text or a shape.
        func lightest(_ box: CGRect) -> [Int] { all(box).max { $0.reduce(0, +) < $1.reduce(0, +) } ?? [] }
    }

    static func rgb(_ hex: UInt32) -> [Int] { [Int(hex >> 16 & 0xff), Int(hex >> 8 & 0xff), Int(hex & 0xff)] }

    static func near(_ a: [Int], _ hex: UInt32, _ most: Int = 5) -> Bool { zip(a, rgb(hex)).allSatisfy { abs($0 - $1) <= most } }

    func draw(_ view: some View, _ size: CGSize, _ palette: PocketPalette? = .dark, back: Color = .black) throws -> Pixels {
        let sized = view.frame(width: size.width, height: size.height, alignment: .topLeading).background(back)
        let shown = palette.map { AnyView(sized.environment(\.pocketPalette, $0)) } ?? AnyView(sized)
        let renderer = ImageRenderer(content: shown)
        renderer.scale = CGFloat(drawScale)
        let image = try #require(renderer.cgImage)
        let (w, h) = (Int(size.width) * drawScale, Int(size.height) * drawScale)
        return Pixels(bytes: try #require(K3DRimTests.rgba(image, w, h)), width: w, height: h)
    }

    static let nowSize = CGSize(width: 300, height: PocketMeasures.phone.screenHeight - 19)

    func now(_ state: AppState, _ palette: PocketPalette?, cover: CGImage? = nil, back: Color = .black) throws -> Pixels {
        try draw(PocketNowPlaying(state: state, input: { _ in })
            .environment(\.pocketMeasures, .phone)
            .environment(\.artwork, Artwork { _ in cover })
            .environment(\.animationTime, 1), Self.nowSize, palette, back: back)
    }

    /// The built numbers on Mac and White, and the spec's in Dark.
    @Test func theColorsAreTheSpecs() {
        func same(_ color: Color, _ hex: UInt32, _ opacity: Double = 1) -> Bool { color == Color(hex: hex, opacity: opacity) }
        for p in [PocketPalette.mac, .white] {
            #expect(same(p.nowTitle, 0x000000) && same(p.nowLine, 0x1e1e1e) && same(p.nowCount, 0x292929) && same(p.times, 0x000000))
            #expect(same(p.quality, 0x292929) && same(p.dolby, 0x1e2227))
            #expect(same(p.modeOff, 0xb4bcc5) && same(p.modeOn, 0x4f5965) && same(p.modeDigit, 0xffffff))
            #expect(same(p.sliderChosen, 0x000000) && same(p.sliderOther, 0x8a9099) && same(p.sliderName, 0x1e1e1e))
            #expect(p.barTrack == PocketPalette.Fade(hex: Pocket.barTrackStops))
            #expect(p.barReflectionEmpty == PocketPalette.Fade(Color(hex: 0xffffff, opacity: 0.55), Color(hex: 0xffffff, opacity: 0)))
            #expect(p.barReflectionFill == PocketPalette.Fade(hex: [(0, 0xb4ecf8), (0.18, 0xc9f5ff), (1, 0xd3f3fe)]))
            #expect(p.coverEdge == nil && same(p.sun, 0x1b1f24))
            #expect(same(p.shapeFirst, 0xcfd8e2) && same(p.shapeSecond, 0xe1e7ee) && same(p.sweep, 0xffffff, 0.65))
            #expect([p.emptyCoverTop, p.emptyCoverBottom, p.emptyCoverNote] == [0xd5dee8, 0xa9b8c8, 0xffffff])
            #expect(p.emptyCoverDimTop == nil && p.emptyCoverDimBottom == nil && p.emptyCoverDimNote == nil)
        }
        let d = PocketPalette.dark
        #expect(same(d.nowTitle, 0xffffff) && same(d.nowLine, 0xe4e7ea) && same(d.nowCount, 0xc9ced4) && same(d.times, 0xf2f4f6))
        #expect(same(d.quality, 0xc9ced4) && same(d.dolby, 0xc9ced4))
        #expect(same(d.modeOff, 0x59626c) && same(d.modeOn, 0xc5ccd4) && same(d.modeDigit, 0x1b1f24))
        #expect(same(d.sliderChosen, 0xffffff) && same(d.sliderOther, 0x8b95a0) && same(d.sliderName, 0xe4e7ea))
        #expect(d.barTrack == PocketPalette.Fade(hex: [
            (0, 0x0b0c0e), (0.04, 0x0b0c0e), (0.09, 0x41464c), (0.28, 0x383c42), (0.5, 0x33373c), (0.54, 0x282b2f),
            (0.74, 0x2b2e33), (0.88, 0x303338), (0.94, 0x2c2f34), (0.97, 0x0e0f11), (1, 0x0e0f11),
        ]))
        #expect(d.barReflectionEmpty == PocketPalette.Fade(Color(hex: 0xffffff, opacity: 0.08), Color(hex: 0xffffff, opacity: 0)))
        #expect(d.barReflectionFill == PocketPalette.Fade(Color(hex: 0x5aaff0, opacity: 0.5), Color(hex: 0x5aaff0, opacity: 0.25)))
        #expect(d.coverEdge == Color(hex: 0xffffff, opacity: 0.1) && same(d.sun, 0xf2f4f6))
        #expect(same(d.shapeFirst, 0x434b54) && same(d.shapeSecond, 0x31373e) && same(d.sweep, 0xffffff, 0.11))
        #expect([d.emptyCoverTop, d.emptyCoverBottom, d.emptyCoverNote] == [0x4b555f, 0x31383f, 0x8f99a3])
        #expect(d.emptyCoverDimTop == 0x34393f && d.emptyCoverDimBottom == 0x272a2e && d.emptyCoverDimNote == 0x626a73)
    }

    /// Title, artist, count, times and the mode icons, in the ink that is drawn.
    @Test func nowPlayingDrawsTheDarkInks() throws {
        let m = PocketMeasures.phone
        var s = PocketSnapshotTests().filledNow()
        s.shuffle = true; s.repeatMode = .off
        let p = try now(s, .dark)
        func line(_ i: Int) -> CGRect { CGRect(x: m.nowTextLeft, y: m.nowTextTops[i], width: 60, height: i == 0 ? 15 : 11.7) }
        for (i, want) in [0xffffff, 0xe4e7ea, 0xe4e7ea, 0xc9ced4].enumerated() {
            #expect(Self.near(p.lightest(line(i)), UInt32(want)), "line \(i): \(p.lightest(line(i)))")
        }
        let row = Self.nowSize.height - 13.6 - m.nowRowLift - 22
        let time = p.lightest(CGRect(x: 21, y: row, width: 26, height: 22))
        #expect(Self.near(time, 0xf2f4f6), "the time: \(time)")
        // Shuffle (on) ends 38 from the right, repeat (off) 12.
        let on = p.lightest(CGRect(x: 246, y: 7, width: 16, height: 14)), off = p.lightest(CGRect(x: 272, y: 7, width: 16, height: 14))
        #expect(Self.near(on, 0xc5ccd4) && Self.near(off, 0x59626c), "shuffle on \(on), repeat off \(off)")
        s.nowMode = .volume; s.overlayUntil = 10
        let speaker = try now(s, .dark).lightest(CGRect(x: 21, y: row, width: 14, height: 22))
        #expect(Self.near(speaker, 0xf2f4f6), "the speaker: \(speaker)")
    }

    /// The slider: the chosen word, the other word and the name.
    @Test func theSliderDrawsTheDarkInks() throws {
        let slider = Labels.Slider(name: "Shuffle", stops: ["Off", "Songs"], index: 0)
        let p = try draw(SliderView(slider: slider), CGSize(width: 300, height: 206))
        let left = PocketNowPlaying.barLeft, right = left + PocketNowPlaying.barWidth
        let chosen = p.lightest(CGRect(x: left - 12, y: 158, width: 24, height: 13))
        let other = p.lightest(CGRect(x: right - 18, y: 158, width: 36, height: 13))
        let name = p.lightest(CGRect(x: 125, y: 190, width: 50, height: 13))
        #expect(Self.near(chosen, 0xffffff) && Self.near(other, 0x8b95a0) && Self.near(name, 0xe4e7ea), "\(chosen) \(other) \(name)")
    }

    /// The empty bar's tube, and its reflection: faint white under it, blue under the fill.
    @Test func theBarAndItsReflectionAreDark() throws {
        let p = try draw(SoftBar(fraction: 0.5), CGSize(width: 100, height: 30))
        #expect(Self.near(p.at(75, 13.2 * 0.28), 0x383c42, 6), "the track: \(p.at(75, 13.2 * 0.28))")
        #expect(p.at(75, 0.3).allSatisfy { $0 < 24 }, "the track's edge: \(p.at(75, 0.3))")
        let empty = p.at(75, 14), blue = p.at(25, 14)
        #expect(empty.allSatisfy { $0 < 45 }, "under the empty part: \(empty)")
        #expect(blue[2] > blue[0] + 20 && blue[2] < 150, "under the fill: \(blue)")
        // The blue fill does not change.
        let white = try draw(SoftBar(fraction: 0.5), CGSize(width: 100, height: 30), .white)
        #expect(p.at(25, 6) == white.at(25, 6))
        // The scrub bar takes the same track.
        let scrub = try draw(ScrubTrack(fraction: 0), CGSize(width: 100, height: 30))
        #expect(Self.near(scrub.at(75, 13.2 * 0.28), 0x383c42, 6))
    }

    @Test func theSunsAndTheQualityMarksAreLight() throws {
        let sun = try draw(BrightnessSun(disc: 4.2, rays: 5.8...8.6, box: 19.2), CGSize(width: 20, height: 20)).at(9.6, 9.6)
        #expect(Self.near(sun, 0xf2f4f6), "the sun: \(sun)")
        for badge in AudioBadge.allCases {
            let ink = try draw(AudioBadgeLine(badge: badge), CGSize(width: 120, height: 24)).lightest(CGRect(x: 0, y: 0, width: 120, height: 24))
            #expect(Self.near(ink, 0xc9ced4), "\(badge.rawValue): \(ink)")
        }
    }

    /// Repeat One: a dark "1" on the light circle.
    @Test func theOneOfRepeatOneIsDark() throws {
        let size = CGSize(width: 16, height: 16), circle = CGRect(x: 2.5, y: 9, width: 2.5, height: 4.5)
        func digit(_ palette: PocketPalette) throws -> [[Int]] {
            try draw(ModeIcon(kind: .repeatOne).foregroundStyle(palette.modeOn), size, palette, back: .red).all(circle)
        }
        let dark = try digit(.dark).contains { Self.near($0, 0x1b1f24, 12) }
        let white = try digit(.white).contains { Self.near($0, 0xffffff, 12) }
        #expect(dark && white, "dark \(dark), white \(white)")
    }

    /// The empty cover, its note, its reflection, and the Always-On card's fixed values.
    @Test func theEmptyCoverIsDark() throws {
        let size = CGSize(width: 100, height: 100), box = CGRect(x: 0, y: 0, width: 100, height: 100)
        let p = try draw(CoverArt(image: nil, notesSize: 54), size)
        #expect(Self.near(p.at(3, 0.5), 0x4b555f) && Self.near(p.at(3, 99.5), 0x31383f) && Self.near(p.lightest(box), 0x8f99a3))
        let off = try draw(CoverArt(image: nil, notesSize: 54, dim: true), size)
        #expect(Self.near(off.at(3, 0.5), 0x34393f) && Self.near(off.at(3, 99.5), 0x272a2e) && Self.near(off.lightest(box), 0x626a73))
        // White's Always-On keeps the built formula.
        let white = try draw(CoverArt(image: nil, notesSize: 54, dim: true), size, .white)
        let want = [0xd5, 0xde, 0xe8].map { Int(LockDim.table[$0]) }
        #expect(zip(white.at(3, 0.5), want).allSatisfy { abs($0 - $1) <= 5 }, "\(white.at(3, 0.5)), want \(want)")
        // `reflection` is called on a cover that is not installed: it must still take the palette.
        func reflection(_ palette: PocketPalette) throws -> [Int] {
            try draw(CoverArt(image: nil).reflection(side: 100, height: 40, strength: 0.35), CGSize(width: 100, height: 40), palette).at(50, 1)
        }
        let dark = try reflection(.dark), light = try reflection(.white)
        #expect(dark.allSatisfy { $0 < 45 } && light.allSatisfy { $0 > 55 }, "dark \(dark), white \(light)")
    }

    /// The line inside the cover's edge: in Dark only, on a cover and on the empty cover.
    @Test func onlyDarkHasACoverEdge() throws {
        let m = PocketMeasures.phone, y = m.nowCoverTop + 70
        let cover = try #require(PocketSnapshotTests.solidImage(red: 0.2, green: 0.2, blue: 0.2))
        func edge(_ palette: PocketPalette, _ image: CGImage?) throws -> Int {
            let p = try now(PocketSnapshotTests().filledNow(), palette, cover: image)
            let line = (0...5).map { p.pixel(Int(m.nowCoverLeft) * drawScale + $0, Int(y) * drawScale)[1] }.max() ?? 0
            return line - p.at(m.nowCoverLeft + 5, y)[1]
        }
        for image in [cover, nil] {
            let dark = try edge(.dark, image), white = try edge(.white, image)
            #expect(dark >= 8 && white <= 2, "\(image == nil ? "empty" : "real") cover: dark \(dark), white \(white)")
        }
    }

    @Test func theShapesAndTheSweepAreDark() throws {
        let p = try draw(ShapeRow(first: 90, second: 70, selected: false, height: 44), CGSize(width: 150, height: 44))
        // 9 + 7 + 7 points, in the middle of 44.
        #expect(Self.near(p.at(50, 15), 0x434b54) && Self.near(p.at(50, 30), 0x31373e), "\(p.at(50, 15)) \(p.at(50, 30))")
        let box = CGRect(x: 0, y: 0, width: 100, height: 40)
        let dark = try draw(LoadingSweep(phase: 0.5), box.size).lightest(box)[0]
        let white = try draw(LoadingSweep(phase: 0.5), box.size, .white).lightest(box)[0]
        #expect(dark > 10 && dark < 50 && white > 130, "the sweep: dark \(dark), white \(white)")
        // The empty Now Playing: no built shape color stays.
        let empty = try now(PocketSnapshotTests().emptyNow(older: false), .dark)
        let m = PocketMeasures.phone
        let first = empty.at(m.nowTextLeft + 4, m.nowTextTops[0] + 8), second = empty.at(m.nowTextLeft + 4, m.nowTextTops[1] + 6)
        #expect(first.allSatisfy { $0 < 120 } && second.allSatisfy { $0 < 100 }, "\(first) \(second)")
    }

    /// With no palette set, and with White's, Now Playing is the same picture: the Mac's values.
    @Test func noPaletteIsWhiteOnNowPlaying() throws {
        let cover = PocketSnapshotTests.solidImage(red: 0.85, green: 0.35, blue: 0.2)
        for (name, s) in Self.states() {
            let none = try now(s, nil, cover: cover, back: .white), white = try now(s, .white, cover: cover, back: .white)
            #expect(none.bytes == white.bytes, "\(name)")
        }
    }

    static func states() -> [(String, AppState)] {
        let base = PocketSnapshotTests().filledNow()
        func with(_ change: (inout AppState) -> Void) -> AppState { var s = base; change(&s); return s }
        return [
            ("now", with { $0.shuffle = true; $0.audioQuality = true; $0.audioReport = AudioBadgeReport(.lossless, track: "h0") }),
            ("repeat-one", with { $0.repeatMode = .one; $0.audioQuality = true; $0.audioReport = AudioBadgeReport(.dolbyAtmos, track: "h0") }),
            ("scrub", with { $0.nowMode = .scrub }),
            ("volume", with { $0.nowMode = .volume; $0.overlayUntil = 10; $0.volume = 40 }),
            ("shuffle-slider", with { $0.nowMode = .shuffle; $0.overlayUntil = 10 }),
        ]
    }

    /// The pictures for the MATCH, 3x, SE and Pro Max: `dark-<phone>-<state>-<dark or white>.png`.
    /// `screenGlass` gives the glass; the title bar and the rows get their colors from their own PR.
    @Test func darkAndWhitePicturesForTheMatch() throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let drawn = ZStack {
            LinearGradient(colors: [Color(hex: 0x101a2c), Color(hex: 0x2b4a63)], startPoint: .top, endPoint: .bottom)
            Circle().fill(Color(hex: 0xd98a4b)).frame(width: 260, height: 260).offset(x: 60, y: 40)
        }.frame(width: 640, height: 640).clipped()
        let cover = try #require(ImageRenderer(content: drawn).cgImage)
        let library = PocketSnapshotTests().phoneLibrary()
        var brightness = library, list = library
        brightness.stack = [.main, .settings, .brightness].map { Frame(screen: $0) }
        brightness.brightness = 100
        list.stack = [Frame(screen: .main), Frame(screen: .albums)]
        list.loadedTracks = []; list.top.loading = true
        var pictures: [(String, AppState, CGImage?)] = Self.states().map { ($0.0, $0.1, cover) }
        pictures.append(("no-cover", PocketSnapshotTests().filledNow(), nil))
        pictures.append(("brightness", brightness, cover))
        pictures.append(("loading-list", list, cover))
        pictures.append(("loading-song", PocketSnapshotTests().emptyNow(older: false), cover))
        for phone in PocketSnapshotTests.phones where phone.name != "16" {
            for (name, state, art) in pictures {
                for (look, glass) in [("dark", ScreenGlass.dark), ("white", .white)] {
                    var s = state
                    s.screenGlass = glass
                    let view = PocketSkin(state: s, interactive: false, phone: true)
                        .environment(\.pocketPalette, PocketPalette.set(glass))
                        .environment(\.phoneSafeArea, phone.safe)
                        .environment(\.artwork, Artwork { _ in art })
                        .environment(\.animationTime, 0.75)
                        .frame(width: phone.size.width, height: phone.size.height)
                    let renderer = ImageRenderer(content: view)
                    renderer.scale = 3
                    let png = NSBitmapImageRep(cgImage: try #require(renderer.cgImage)).representation(using: .png, properties: [:])
                    try #require(png).write(to: URL(fileURLWithPath: dir).appendingPathComponent("dark-\(phone.name)-\(name)-\(look).png"))
                }
            }
        }
    }
}
