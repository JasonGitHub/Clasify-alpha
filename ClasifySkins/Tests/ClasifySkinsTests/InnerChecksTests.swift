import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// Issue #1220 (checks of the album screen's first build, tests and pictures only):
/// 1. the open and the close as films, frame by frame from the reducer's own spring
///    (`AppState.innerFold`, `innerPlace`), on the Duo and on a phone on its side, with checks for
///    jumps, empty frames and the shadow under the pages;
/// 2. loading with the bottom bar;
/// 3. an iPhone SE on its side and the iPhone app on an iPad, closed and open.
/// Pictures in `SNAPSHOT_DIR/inner-checks/`.
@Suite @MainActor struct InnerChecksTests {
    static let duo = InnerAlbumScreenSnapshotTests.duo, side = InnerAlbumScreenSnapshotTests.side
    static func at(_ t: Double) -> Dependencies { InnerSleeveSnapshotTests.at(t) }
    /// The films' frame step: 60 a second, the slowest rate the screen draws at.
    static let step = 1.0 / 60

    // MARK: Drawing

    /// RGBA bytes of a frame, in sRGB, row by row, `scale` pixels per window point.
    struct Frame {
        let width: Int, height: Int, scale: Int
        let bytes: [UInt8]

        /// The color at window point (x, y).
        func rgb(_ x: Double, _ y: Double) -> (r: Int, g: Int, b: Int) {
            let px = min(max(Int(x * Double(scale)), 0), width - 1), py = min(max(Int(y * Double(scale)), 0), height - 1)
            let i = (py * width + px) * 4
            return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
        }

        /// The mean of r, g and b over the whole frame, 0...255.
        var mean: Double {
            var sum = 0
            for i in stride(from: 0, to: bytes.count, by: 4) { sum += Int(bytes[i]) + Int(bytes[i + 1]) + Int(bytes[i + 2]) }
            return Double(sum) / Double(bytes.count / 4 * 3)
        }

        /// The mean difference per channel from `other`, 0...255.
        func diff(_ other: Frame) -> Double {
            var sum = 0
            for i in 0..<bytes.count where i % 4 != 3 { sum += abs(Int(bytes[i]) - Int(other.bytes[i])) }
            return Double(sum) / Double(bytes.count / 4 * 3)
        }
    }

    /// The album screen as the app draws it at a moment (`InnerAlbumScreen`'s frame), saved as
    /// `inner-checks/<name>.png`.
    @discardableResult
    func draw(_ s: AppState, size: CGSize, place: Double? = nil, fold: Double? = nil, at t: Double = 200,
              scale: Int = 1, light: Double? = nil, _ name: String) throws -> Frame {
        let view = InnerAlbumFrame(state: s, place: place ?? s.innerPlace(at: t), size: size,
                                   fold: fold ?? s.innerFold(at: t), scrolls: false, lightTime: light)
            .environment(\.artwork, InnerAlbumScreenSnapshotTests.art)
        let renderer = ImageRenderer(content: view)
        renderer.scale = CGFloat(scale)
        let image = try #require(renderer.cgImage, "\(name): no picture")
        let w = image.width, h = image.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        bytes.withUnsafeMutableBytes { raw in
            let context = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            let url = URL(fileURLWithPath: dir).appendingPathComponent("inner-checks/\(name).png")
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) { try? png.write(to: url) }
        }
        return Frame(width: w, height: h, scale: scale, bytes: bytes)
    }

    /// Cover c4's color as `draw` reads it: the middle cover of the Duo's album screen. (The flat
    /// cover's own color, read through `NSColor` as `InnerAlbumScreenSnapshotTests.flat` does, is
    /// some 15 off in this byte read, so the same path is the reference.)
    func c4() throws -> (r: Int, g: Int, b: Int) {
        let m = InnerMeasures.duo
        return try draw(InnerHostSnapshotTests.wide(), size: Self.duo, scale: 3, "reference-c4").rgb(m.center, m.top + m.side / 2)
    }

    /// Album 4 in the middle with 12 songs, opened by a tap at 103 (as the reducer opens it). The
    /// state is the same at every window size: only the drawing scales.
    static func opened(_ size: CGSize) -> AppState { InnerSleeveSnapshotTests.opened() }

    // MARK: 1. The open and the close, frame by frame

    struct Film {
        var folds: [Double] = [], diffs: [Double] = [], means: [Double] = [], shadows: [Int] = []
    }

    /// The film of the spring that `s.inner.move` holds from `start`, every `step`, until 3 frames
    /// after it rests. The darkest grey in a band just under the song page's foot, on the song
    /// page's half (the pages' shadow when open; the middle cover's shadow below it when closed).
    func film(_ s: AppState, from start: Double, size: CGSize, _ name: String) throws -> Film {
        let move = try #require(s.inner.move, "\(name): no open or close move")
        let layout = InnerLayout(width: size.width, height: size.height), m = layout.measures, k = layout.scale
        let left = (Double(size.width) - m.width * k) / 2
        let rest = InnerAlbumScreen.restTime(move)
        let count = Int(((rest - start) / Self.step).rounded(.up)) + 3
        var out = Film(), last: Frame?
        for i in 0...count {
            let t = start + Double(i) * Self.step
            let frame = try draw(s, size: size, at: t, "\(name)-\(String(format: "%03d", i))")
            out.folds.append(s.innerFold(at: t))
            out.means.append(frame.mean)
            if let last { out.diffs.append(frame.diff(last)) }
            var darkest = 255
            let foot = m.pagesTop + m.pageSide
            for y in stride(from: foot + 2, through: foot + 14, by: 2) {
                for x in stride(from: m.spine + 40, through: m.spine + m.songPage - 40, by: 20) {
                    let c = frame.rgb(left + x * k, y * k)
                    darkest = min(darkest, (c.r + c.g + c.b) / 3)
                }
            }
            out.shadows.append(darkest)
            last = frame
        }
        return out
    }

    /// The faults a film can show: a fold step much larger than its neighbours (a jump), a frame
    /// much darker than the others (an empty frame), a frame that changes far more than the ones
    /// beside it, and the shadow under the page going and coming back.
    func check(_ f: Film, _ name: String) {
        let steps = zip(f.folds.dropFirst(), f.folds).map { abs($0 - $1) }
        print("Inner film \(name): \(f.folds.count) frames; folds \(f.folds.map { String(format: "%.3f", $0) })")
        print("Inner film \(name): frame changes \(f.diffs.map { String(format: "%.2f", $0) })")
        print("Inner film \(name): means \(f.means.map { String(format: "%.1f", $0) })")
        print("Inner film \(name): shadow under the page \(f.shadows)")
        // No jump: the spring moves at most 0.2 of the fold in one frame at 60 a second.
        #expect((steps.max() ?? 0) <= 0.2, "\(name): fold jumps \(steps.max() ?? 0) in one frame")
        // No empty frame: no frame's mean more than 15 under the darker of its two ends.
        let floor = min(f.means.first ?? 0, f.means.last ?? 0) - 15
        let empty = f.means.enumerated().filter { $0.element < floor }.map(\.offset)
        #expect(empty.isEmpty, "\(name): empty or dark frames \(empty)")
        // No picture jump: no frame-to-frame change more than 3 times the larger of its neighbours.
        var jumps: [Int] = []
        for i in f.diffs.indices where f.diffs[i] > 1 {
            let before = i > 0 ? f.diffs[i - 1] : 0, after = i + 1 < f.diffs.count ? f.diffs[i + 1] : 0
            if f.diffs[i] > 3 * max(before, after, 0.3) { jumps.append(i + 1) }
        }
        #expect(jumps.isEmpty, "\(name): frames that jump \(jumps)")
        // The film ends where it rests: no change over its last 3 frames.
        #expect(f.diffs.suffix(3).allSatisfy { $0 < 0.05 }, "\(name): still moving at its end \(f.diffs.suffix(3))")
    }

    @Test(arguments: ["duo", "side"])
    func theOpenFrameByFrame(name: String) throws {
        let size = name == "duo" ? Self.duo : Self.side
        let s = Self.opened(size)
        #expect(s.inner.open && s.inner.move != nil)
        let f = try film(s, from: 103, size: size, "\(name)-open")
        #expect((f.folds.first ?? 1) < 0.05 && abs((f.folds.last ?? 0) - 1) <= CoverFlowSpring.restGap, "\(name): open film from \(f.folds.first ?? -1) to \(f.folds.last ?? -1)")
        check(f, "\(name)-open")
        // The open pages cast their shadow at rest (darker than the background beside them).
        let rest = f.shadows.last ?? 255
        #expect(rest < (f.shadows.first ?? 0), "\(name): no shadow under the open page (\(rest))")
    }

    @Test(arguments: ["duo", "side"])
    func theCloseFrameByFrame(name: String) throws {
        let size = name == "duo" ? Self.duo : Self.side
        var s = Self.opened(size)
        _ = reduce(&s, .albumClose, Self.at(110))
        #expect(!s.inner.open && s.inner.move != nil)
        let f = try film(s, from: 110, size: size, "\(name)-close")
        #expect((f.folds.first ?? 0) > 0.95 && abs(f.folds.last ?? 1) <= CoverFlowSpring.restGap, "\(name): close film from \(f.folds.first ?? -1) to \(f.folds.last ?? -1)")
        check(f, "\(name)-close")
    }

    // MARK: 2. Loading with the bar

    /// The albums not read yet (the screen's read runs), and a song that plays: the bar shows it
    /// over the loading look. `known`: the song's own row is in the library (else only its ID).
    static func loadingWithBar(_ size: CGSize, known: Bool) -> AppState {
        var s = InnerAlbumScreenSnapshotTests.albums()
        s.library[0].tracks[4].title = "Song Five"
        s.library[0].tracks[4].artist = "Artist Four"
        if !known { s.library = [] }
        s.loadedTracks = []
        _ = reduce(&s, .screenShape(.wide), at(100))
        s.current = TrackRef(playlist: Playlist.libraryID, track: "t4")
        s.t = 40
        s.isPlaying = true
        return s
    }

    @Test(arguments: ["duo", "side"])
    func loadingShowsTheBarWithThePlayingSong(name: String) throws {
        let size = name == "duo" ? Self.duo : Self.side
        let m = InnerLayout(width: size.width, height: size.height).measures
        for known in [true, false] {
            let s = Self.loadingWithBar(size, known: known)
            #expect(s.innerLook == .loading, "\(name): look \(s.innerLook)")
            #expect(s.innerBar == s.current, "\(name): the bar's song")
            let shot = try draw(s, size: size, scale: 3, light: 0.75, "\(name)-loading-bar\(known ? "" : "-unknown-song")")
            let y = m.barTop + m.barHeight / 2
            // The bar's glass (white 13 % over the loading backdrop) between the words and the keys.
            let glass = shot.rgb(m.barLeft + m.barWidth * 0.55, y), outside = shot.rgb(m.barLeft - 8, y)
            #expect(glass.r + glass.g + glass.b > outside.r + outside.g + outside.b + 30, "\(name): no bar glass \(glass) over \(outside)")
            // The cover: the song's own (c4) when known, else the empty cover.
            let cover = shot.rgb(m.barLeft + 10 + m.barCover / 2, y)
            let want = try c4()
            if known { #expect(InnerAlbumScreenSnapshotTests().near(cover, want), "\(name): bar cover \(cover), want \(want)") }
            // The title in white in the bar.
            var brightest = 0
            for x in stride(from: m.barLeft + 10 + m.barCover + 14, to: m.barLeft + 10 + m.barCover + 120, by: 1) {
                for dy in stride(from: -14.0, to: 0, by: 1) {
                    let c = shot.rgb(x, y + dy)
                    brightest = max(brightest, min(c.r, c.g, c.b))
                }
            }
            #expect(brightest > 200, "\(name): no song title in the bar (\(brightest))")
            // The loading shapes end above the bar.
            let shapesFoot = m.top + m.side + m.titleGap + m.titleLine + m.subtitleGap + m.artistLine
            #expect(shapesFoot < m.barTop, "\(name): the loading shapes reach the bar (\(shapesFoot) over \(m.barTop))")
        }
    }

    // MARK: 3. iPhone SE on its side and the iPhone app on an iPad

    /// The sizes: the SE on its side (667 x 375), and the two windows an iPad can give the iPhone
    /// app on its side (the iPhone 8 window, 667 x 375, on smaller iPads, and the iPhone 11 Pro
    /// Max window, 896 x 414, on larger ones).
    static let sizes: [(name: String, size: CGSize)] = [
        ("se", CGSize(width: 667, height: 375)),
        ("ipad-iphone-896", CGSize(width: 896, height: 414)),
    ]

    @Test(arguments: [0, 1])
    func otherSizesClosedAndOpen(index: Int) throws {
        let (name, size) = Self.sizes[index]
        let layout = InnerLayout(width: size.width, height: size.height), m = layout.measures, k = layout.scale
        let left = (Double(size.width) - m.width * k) / 2
        #expect(PhoneScreen.shape(width: Double(size.width), height: Double(size.height)) == .wide, "\(name): not wide")
        let s = Self.opened(size)
        var closed = s
        _ = reduce(&closed, .albumClose, Self.at(110))
        let c = try draw(closed, size: size, at: 120, scale: 2, "\(name)-closed")
        let o = try draw(s, size: size, at: 120, scale: 2, "\(name)-open")
        // The middle cover where the layout puts it, on the window.
        let mid = c.rgb(left + m.center * k, (m.top + m.side / 2) * k), want = try c4()
        #expect(InnerAlbumScreenSnapshotTests().near(mid, want), "\(name): middle cover \(mid)")
        // Everything the open album and the bar need lies inside the window.
        for (what, x0, x1) in [("pages", m.pagesLeft, m.pagesLeft + m.pageSide + m.songPage),
                               ("bar", m.barLeft, m.barLeft + m.barWidth)] {
            let a = left + x0 * k, b = left + x1 * k
            print("Inner size \(name): \(what) from \(a) to \(b) of \(size.width)")
            #expect(a >= 0 && b <= Double(size.width), "\(name): the \(what) leave the window (\(a) to \(b))")
        }
        // Open: the left page shows the cover.
        let page = o.rgb(left + (m.pagesLeft + 60) * k, (m.pagesTop + 60) * k)
        #expect(InnerAlbumScreenSnapshotTests().near(page, want, 40), "\(name): open cover page \(page)")
        _ = try draw(InnerChecksTests.loadingWithBar(size, known: true), size: size, scale: 2, light: 0.75, "\(name)-loading-bar")
    }
}
