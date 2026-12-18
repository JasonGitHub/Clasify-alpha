import ClasifyCore
import SwiftUI

/// CLA-272 (Jason "ok" 23:44 JST 12-13): the audio quality mark under the count on the iPhone's
/// Now Playing, from Designer 2's pictures (`design-review/iphone-cx/audio-badges/`): the wave
/// mark (14.3 x 9.02) and "Lossless" or "Hi-Res Lossless" (semibold, #292929), or the Dolby
/// Atmos or Dolby Audio logo (9 high, #1e2227). Its top is the count line's baseline; the places
/// below it are the pictures': the wave's top 7.18 down, the words' baseline 14.84 down and
/// 17.9 right, the logo's top 8.31 down (set by an overlay of CI's picture on Designer 2's).
struct AudioBadgeLine: View {
    let badge: AudioBadge
    @Environment(\.badgeWordsAsPath) private var wordsAsPath  // PROBE ONLY

    static let ink = Color(hex: 0x292929), dolbyInk = Color(hex: 0x1e2227)
    static let waveTop: CGFloat = 7.18, wordsBaseline: CGFloat = 14.84, wordsLeft: CGFloat = 17.9
    static let dolbyTop: CGFloat = 8.31, dolbyHeight: CGFloat = 9
    /// Designer 2's size: the system font's semibold at 9.52 has the pictures' cap height, 6.92.
    static let wordsSize: CGFloat = 9.52

    /// A point with no size at the count's baseline; each part hangs from it. Overlays take no
    /// room, so the words can sit by their baseline.
    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .overlay(alignment: .topLeading) { mark }
            .overlay(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) { words }
            .overlay(alignment: .topLeading) { pathWords }  // PROBE ONLY
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(badge.rawValue)
    }

    @ViewBuilder private var mark: some View {
        switch badge {
        case .lossless, .hiResLossless:
            MarkShape(WaveMark.fillPath, viewBox: WaveMark.viewBox)
                .fill(Self.ink, style: FillStyle(eoFill: true))
                .frame(width: 14.3, height: 14.3 * WaveMark.viewBox.height / WaveMark.viewBox.width)
                .fixedSize()
                .offset(y: Self.waveTop)
        case .dolbyAtmos:
            dolby(DolbyAtmosMark.fillPath, viewBox: DolbyAtmosMark.viewBox)
        case .dolbyAudio:
            dolby(DolbyAudioMark.fillPath, viewBox: DolbyAudioMark.viewBox, lines: DolbyAudioMark.linePath)
        }
    }

    /// "Lossless" or "Hi-Res Lossless"; the Dolby logos have their words in them.
    @ViewBuilder private var words: some View {
        if (badge == .lossless || badge == .hiResLossless) && !wordsAsPath {
            Text(badge.rawValue).font(.system(size: Self.wordsSize, weight: .semibold)).foregroundStyle(Self.ink)
                .lineLimit(1).fixedSize()
                .offset(x: Self.wordsLeft, y: Self.wordsBaseline)
        }
    }

    /// PROBE ONLY: the words as one shape, its baseline at the words' place.
    @ViewBuilder private var pathWords: some View {
        if (badge == .lossless || badge == .hiResLossless) && wordsAsPath {
            let w = WordPaths.words(badge.rawValue, size: Self.wordsSize)
            ReadyShape(source: w.path).fill(Self.ink)
                .frame(width: w.width, height: w.ascent + w.descent)
                .fixedSize()
                .offset(x: Self.wordsLeft, y: Self.wordsBaseline - w.ascent)
        }
    }

    private func dolby(_ fill: Path, viewBox: CGRect, lines: Path? = nil) -> some View {
        ZStack {
            MarkShape(fill, viewBox: viewBox).fill(Self.dolbyInk, style: FillStyle(eoFill: true))
            if let lines { MarkShape(lines, viewBox: viewBox).fill(Self.dolbyInk) }  // nonzero: strokes and dot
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
