import CoreText
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// Jason 13:44 JST 12-18: "Lossless" and "Hi-Res Lossless" as a shape, like the Dolby logos, so
/// the phone's `scaleEffect` redraws them at the final pixels (a Text is drawn at its unit size
/// and then enlarged, which made the words softer than the marks). Made at run time from the
/// system font the words used (semibold, `AudioBadgeLine.wordsSize`) with Core Text, so no
/// traced outlines live in the code; each string is made once.
enum BadgeWords {
    /// The words with their baseline at `ascent` from the top, `width` long.
    struct Shape: Sendable {
        let path: Path, width: CGFloat, ascent: CGFloat, descent: CGFloat
    }

    @MainActor private static var made: [String: Shape] = [:]

    @MainActor static func shape(_ text: String) -> Shape {
        if let shape = made[text] { return shape }
        #if canImport(UIKit)
        let font = UIFont.systemFont(ofSize: AudioBadgeLine.wordsSize, weight: .semibold) as CTFont
        #else
        let font = NSFont.systemFont(ofSize: AudioBadgeLine.wordsSize, weight: .semibold) as CTFont
        #endif
        let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]))
        var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))
        let path = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var places = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: 0), &places)
            for i in 0..<count {
                guard let glyph = CTFontCreatePathForGlyph(font, glyphs[i], nil) else { continue }  // a space has none
                // Core Text is y up from the baseline; the shape is y down, its baseline at `ascent`.
                path.addPath(glyph, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: places[i].x, ty: ascent))
            }
        }
        let shape = Shape(path: Path(path), width: width, ascent: ascent, descent: descent)
        made[text] = shape
        return shape
    }
}

/// A ready path, moved to the frame's origin.
struct PlacedShape: SwiftUI.Shape {
    let source: Path
    func path(in rect: CGRect) -> Path { source.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)) }
}
