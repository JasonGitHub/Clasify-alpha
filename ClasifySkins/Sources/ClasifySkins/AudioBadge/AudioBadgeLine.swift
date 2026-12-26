import ClasifyCore
import SwiftUI

/// CLA-272 (Jason "ok" 23:44 JST 12-13): the audio quality mark under the count on the iPhone's
/// Now Playing, from Designer 2's pictures (`design-review/iphone-cx/audio-badges/`): the wave
/// mark (14.3 x 9.02) and "Lossless" or "Hi-Res Lossless" (semibold, #292929), or the Dolby
/// Atmos or Dolby Audio logo (9 high, #1e2227). Its top is the count line's baseline; the places
/// below it are the pictures': the wave's top 7.18 down, the words' baseline 14.84 down and
/// 17.9 right, the logo's top 8.31 down (set by an overlay of CI's picture on Designer 2's).
/// Jason 13:44 JST 12-18: the words are a shape too (`BadgeWords`), drawn with the wave as one
/// piece, so the phone's enlargement keeps them as sharp as the Dolby logos.
/// #1159 (Jason "Let's do it" 22:22 JST 12-22): Dolby Atmos is Dolby's own logo picture, tinted.
struct AudioBadgeLine: View {
    let badge: AudioBadge

    @Environment(\.pocketPalette) private var palette
    static let waveTop: CGFloat = 7.18, wordsBaseline: CGFloat = 14.84, wordsLeft: CGFloat = 17.9
    static let dolbyTop: CGFloat = 8.31, dolbyHeight: CGFloat = 9
    /// Designer 2's size: the system font's semibold at 9.52 has the pictures' cap height, 6.92.
    static let wordsSize: CGFloat = 9.52

    /// A point with no size at the count's baseline; each part hangs from it. The overlay
    /// takes no room.
    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .overlay(alignment: .topLeading) { mark }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(badge.rawValue)
    }

    @ViewBuilder private var mark: some View {
        switch badge {
        case .lossless, .hiResLossless:
            lossless
        case .dolbyAtmos:
            atmos
        case .dolbyAudio:
            dolby(DolbyAudioMark.fillPath, viewBox: DolbyAudioMark.viewBox, lines: DolbyAudioMark.linePath)
        }
    }

    /// The wave and "Lossless" or "Hi-Res Lossless" as one piece of shapes: the wave by its top,
    /// the words by their baseline. The Dolby logos have their words in them.
    private var lossless: some View {
        let words = BadgeWords.shape(badge.rawValue)
        let waveHeight = 14.3 * WaveMark.viewBox.height / WaveMark.viewBox.width
        return ZStack(alignment: .topLeading) {
            MarkShape(WaveMark.fillPath, viewBox: WaveMark.viewBox)
                .fill(palette.quality, style: FillStyle(eoFill: true))  // the wave's rule
                .frame(width: 14.3, height: waveHeight)
                .offset(y: Self.waveTop)
            PlacedShape(source: words.path)
                .fill(palette.quality)  // nonzero: the font's rule
                .frame(width: words.width, height: words.ascent + words.descent)
                .offset(x: Self.wordsLeft, y: Self.wordsBaseline - words.ascent)
        }
        .frame(width: Self.wordsLeft + words.width, height: Self.wordsBaseline + words.descent, alignment: .topLeading)
        .fixedSize()
    }

    /// #1159: the Dolby Atmos logo picture (`Resources/dolby-atmos.png`, 665 x 95 px, no margin),
    /// read once. Nil only if the package was built without it.
    @MainActor static let atmosPicture: PlatformImage? = Bundle.module.url(forResource: "dolby-atmos", withExtension: "png")
        .flatMap { PlatformImage.png(at: $0) }

    /// The picture's ink box lands on the traced mark's ink box (12-13 trace, view box 20 545 2525 360,
    /// 9 high, so 63.125 wide; its ink x 20.3-2539.0 = 0.01-62.98 pt, top cut at the view box, bottom
    /// 898.9 = 8.85 pt). The width is that ink width; the height follows the picture (95 / 665), 9.00:
    /// 0.15 pt lower at the bottom, because the trace was cut 4 units at the top and is a little wider
    /// for its height. On the 440 pt phone at 3x (3.92 px per pt) that is 247 x 35 px, as today.
    static let atmosWidth: CGFloat = 62.97
    static var atmosHeight: CGFloat { atmosWidth * 95 / 665 }

    /// A template tinted `PocketPalette.dolby`, drawn from the 95 px picture at the size it takes on screen
    /// (largest about 53 px high), so it is never enlarged past 1:1.
    @ViewBuilder private var atmos: some View {
        if let picture = Self.atmosPicture {
            Image(platformImage: picture)
                .renderingMode(.template)
                .resizable()
                .interpolation(.high)
                .antialiased(true)
                .foregroundStyle(palette.dolby)
                .frame(width: Self.atmosWidth, height: Self.atmosHeight)
                .fixedSize()
                .offset(y: Self.dolbyTop)
        }
    }

    private func dolby(_ fill: Path, viewBox: CGRect, lines: Path? = nil) -> some View {
        ZStack {
            MarkShape(fill, viewBox: viewBox).fill(palette.dolby, style: FillStyle(eoFill: true))
            if let lines { MarkShape(lines, viewBox: viewBox).fill(palette.dolby) }  // nonzero: strokes and dot
        }
        .frame(width: Self.dolbyHeight * viewBox.width / viewBox.height, height: Self.dolbyHeight)
        .fixedSize()
        .clipped()  // the logo's top is cut at its view box, as in the pictures
        .offset(y: Self.dolbyTop)
    }
}

/// A mark drawn in its SVG view box, scaled to the frame it gets. The path is parsed once, in
/// the mark's file.
struct MarkShape: Shape {
    let source: Path, viewBox: CGRect

    init(_ source: Path, viewBox: CGRect) {
        self.source = source
        self.viewBox = viewBox
    }

    func path(in rect: CGRect) -> Path {
        let t = CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / viewBox.width, y: rect.height / viewBox.height)
            .translatedBy(x: -viewBox.minX, y: -viewBox.minY)
        return source.applying(t)
    }
}

/// The few SVG path commands the marks use, absolute only: M, L, H, V, C and Z.
enum SVGPathText {
    static func path(_ text: String) -> Path {
        var path = Path()
        var command: Character = " "
        var numbers: [CGFloat] = []
        var token = ""

        func number() {
            if let n = Double(token) { numbers.append(CGFloat(n)) }
            token = ""
        }
        func run() {
            var i = 0
            // Each use checks first that two (or six) numbers are left, so short data draws less
            // and never reads past the list.
            func point() -> CGPoint { defer { i += 2 }; return CGPoint(x: numbers[i], y: numbers[i + 1]) }
            switch command {
            case "M":
                guard i + 1 < numbers.count else { break }
                path.move(to: point())
                while i + 1 < numbers.count { path.addLine(to: point()) }
            case "L":
                guard path.currentPoint != nil else { break }
                while i + 1 < numbers.count { path.addLine(to: point()) }
            case "H":
                guard path.currentPoint != nil else { break }
                for x in numbers { path.addLine(to: CGPoint(x: x, y: path.currentPoint?.y ?? 0)) }
            case "V":
                guard path.currentPoint != nil else { break }
                for y in numbers { path.addLine(to: CGPoint(x: path.currentPoint?.x ?? 0, y: y)) }
            case "C":
                guard path.currentPoint != nil else { break }
                while i + 5 < numbers.count {
                    let (c1, c2, end) = (point(), point(), point())
                    path.addCurve(to: end, control1: c1, control2: c2)
                }
            case "Z":
                if path.currentPoint != nil { path.closeSubpath() }
            default:
                break
            }
            numbers = []
        }

        for ch in text {
            if ch.isLetter {
                number()
                run()
                command = ch
            } else if ch == "-" {
                number()
                token = "-"
            } else if ch.isNumber || ch == "." {
                token.append(ch)
            } else {
                number()
            }
        }
        number()
        run()
        return path
    }
}

extension SVGPathText {
    /// Lines of `width` units, made into outlines, and round dots: filled with the nonzero rule.
    static func lines(_ strokes: [String], width: CGFloat, dots: [CGRect]) -> Path {
        var path = Path()
        for line in strokes { path.addPath(Self.path(line).strokedPath(StrokeStyle(lineWidth: width))) }
        for dot in dots { path.addEllipse(in: dot) }
        return path
    }
}
