import CoreText
import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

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


    /// Round 7: SwiftUI's own size of a Text, and the CTFont SwiftUI resolves for the font.
    @MainActor static func swiftUISize(_ text: String, size: CGFloat, weight: Font.Weight) -> CGSize {
        let view = Text(text).font(.helvetica(size, weight: weight)).fixedSize()
        #if canImport(UIKit)
        return UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: 2000, height: 2000))
        #else
        return NSHostingView(rootView: view).fittingSize
        #endif
    }

    /// The system font (SF) at the weight, as Core Text measures it.
    static func systemWidth(_ text: String, size: CGFloat, bold: Bool) -> CGFloat {
        #if canImport(UIKit)
        let font = UIFont.systemFont(ofSize: size, weight: bold ? .bold : .medium) as CTFont
        #else
        let font = NSFont.systemFont(ofSize: size, weight: bold ? .bold : .medium) as CTFont
        #endif
        let string = CFAttributedStringCreate(nil, text as CFString, [kCTFontAttributeName: font] as CFDictionary)!
        return CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(string), nil, nil, nil))
    }

    static func metrics(_ name: String, _ size: CGFloat, _ k: CGFloat) -> String {
        let a = CTFontCreateWithName(name as CFString, size, nil), b = CTFontCreateWithName(name as CFString, size * k, nil)
        let ha = CTFontGetAscent(a) + CTFontGetDescent(a) + CTFontGetLeading(a)
        let hb = (CTFontGetAscent(b) + CTFontGetDescent(b) + CTFontGetLeading(b)) / k
        return "line h \(f(ha)) vs \(f(hb)) asc \(f(CTFontGetAscent(a))) vs \(f(CTFontGetAscent(b) / k)) lead \(f(CTFontGetLeading(a)))"
    }

    /// Round 8: the string-drawing (TextKit) size, which applies more than plain Core Text.
    static func drawingSize(_ text: String, name: String, size: CGFloat) -> CGSize {
        #if canImport(UIKit)
        let font = UIFont(name: name, size: size)!
        #else
        let font = NSFont(name: name, size: size)!
        #endif
        let string = NSAttributedString(string: text, attributes: [.font: font])
        return string.boundingRect(with: CGSize(width: 2000, height: 2000), options: [.usesLineFragmentOrigin], context: nil).size
    }

    @MainActor static func round7(k: CGFloat) -> [String] {
        var out: [String] = []
        for (text, size, weight) in [("Now Playing", 11.7, Font.Weight.bold), ("615 of 773", 11.7, .bold),
                                     ("Clair de Lune", 17.0, .bold), ("Settings", 11.0, .medium)] as [(String, CGFloat, Font.Weight)] {
            let a = swiftUISize(text, size: size, weight: weight), b = swiftUISize(text, size: size * k, weight: weight)
            out.append("R7 \(text): SwiftUI w \(f(a.width)) vs \(f(b.width / k)) h \(f(a.height)) vs \(f(b.height / k)); "
                       + "SF w \(f(systemWidth(text, size: size, bold: weight == .bold))) vs \(f(systemWidth(text, size: size * k, bold: weight == .bold) / k))")
            let name = weight == .bold ? "HelveticaNeue-Bold" : "HelveticaNeue-Medium"
            let da = drawingSize(text, name: name, size: size), db = drawingSize(text, name: name, size: size * k)
            out.append("R8 \(text): drawing w \(f(da.width)) vs \(f(db.width / k)) h \(f(da.height)) vs \(f(db.height / k))")
            out.append("R7   HN " + metrics(weight == .bold ? "HelveticaNeue-Bold" : "HelveticaNeue-Medium", size, k))
        }
        return out
    }

    static func f(_ v: CGFloat) -> String { String(format: "%.3f", Double(v)) }
}
