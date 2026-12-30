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
@Suite(.serialized, .longPictures) @MainActor struct DarkNowPlayingTests {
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

    /// Title, artist, count, times and the mode icons, in the ink that is drawn.

    /// The slider: the chosen word, the other word and the name.

    /// The empty bar's tube, and its reflection: faint white under it, blue under the fill.


    /// Repeat One: a dark "1" on the light circle.

    /// The empty cover, its note, its reflection, and the Always-On card's fixed values.

    /// The line inside the cover's edge: in Dark only, on a cover and on the empty cover.


    /// With no palette set, and with White's, Now Playing is the same picture: the Mac's values.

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
}
