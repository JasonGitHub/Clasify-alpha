import CoreText
import Foundation

/// PROBE ONLY (round 6). Core Text widths of phone words at the unit size and at the size x k,
/// to prove why `SharpText` words come out narrower (suspect: the font's size-dependent tracking).
enum TrakProbe {
    static func width(_ text: String, font name: String, size: CGFloat, extra: [CFString: Any] = [:]) -> CGFloat {
        let font = CTFontCreateWithName(name as CFString, size, nil)
        var attributes: [CFString: Any] = [kCTFontAttributeName: font]
        for (key, value) in extra { attributes[key] = value }
        let string = CFAttributedStringCreate(nil, text as CFString, attributes as CFDictionary)!
        let line = CTLineCreateWithAttributedString(string)
        return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    }

    static func lines(k: CGFloat) -> [String] {
        var out = ["k \(f(k))"]
        for (text, name, size) in [("Now Playing", "HelveticaNeue-Bold", 11.7), ("615 of 773", "HelveticaNeue-Bold", 11.7),
                                   ("Clair de Lune", "HelveticaNeue-Bold", 17.0), ("Settings", "HelveticaNeue-Medium", 11.0)] as [(String, String, CGFloat)] {
            let unit = width(text, font: name, size: size)
            let big = width(text, font: name, size: size * k)
            let kern = width(text, font: name, size: size * k, extra: [kCTKernAttributeName: 1.0])
            let track = width(text, font: name, size: size * k, extra: [kCTTrackingAttributeName: 1.0])
            let n = CGFloat(text.count)
            out.append("\(text) \(f(size)): unit \(f(unit)) big/k \(f(big / k)) diff \(f((big / k / unit - 1) * 100))% "
                       + "kern1 +\(f((kern - big) / n))/glyph track1 +\(f((track - big) / n))/glyph")
        }
        return out
    }

    static func f(_ v: CGFloat) -> String { String(format: "%.3f", Double(v)) }
}
