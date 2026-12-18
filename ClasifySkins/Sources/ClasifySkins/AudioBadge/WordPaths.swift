import CoreText
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// PROBE ONLY (branch claude/text-sharpness-probe): the badge words as one shape, made at run
/// time from the system font with Core Text (no traced outlines in the code), cached once per
/// string. A shape is redrawn at the final pixels after `scaleEffect`, like the Dolby logo.
enum WordPaths {
    struct Words: Sendable {
        let path: Path, width: CGFloat, ascent: CGFloat, descent: CGFloat
    }

    @MainActor private static var cache: [String: Words] = [:]

    @MainActor static func words(_ text: String, size: CGFloat) -> Words {
        let key = "\(text)|\(size)"
        if let hit = cache[key] { return hit }
        #if canImport(UIKit)
        let font = UIFont.systemFont(ofSize: size, weight: .semibold) as CTFont
        #else
        let font = NSFont.systemFont(ofSize: size, weight: .semibold) as CTFont
        #endif
        let string = NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        let line = CTLineCreateWithAttributedString(string)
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
                guard let glyph = CTFontCreatePathForGlyph(font, glyphs[i], nil) else { continue }
                // Core Text is y up from the baseline; the shape is y down with the baseline at `ascent`.
                path.addPath(glyph, transform: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: places[i].x, ty: ascent))
            }
        }
        let made = Words(path: Path(path), width: width, ascent: ascent, descent: descent)
        cache[key] = made
        return made
    }
}

/// PROBE ONLY: whether the badge draws its words as a shape (`WordPaths`).
extension EnvironmentValues {
    @Entry var badgeWordsAsPath = false
}

/// PROBE ONLY: a ready path in its own frame.
struct ReadyShape: Shape {
    let source: Path
    func path(in rect: CGRect) -> Path { source.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)) }
}
