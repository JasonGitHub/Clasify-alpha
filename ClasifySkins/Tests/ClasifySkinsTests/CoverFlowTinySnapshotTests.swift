import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-308 part 1 (Jason "Yes" 19:40 JST 12-17, mock A): a Cover Flow cover that is not in memory
/// draws its small copy (128 px), scaled up smoothly, not the notes square; a cover with no copy
/// keeps the square; a real cover draws as before. Real-size pictures (2x and 1x; SE and Pro Max;
/// White and Blue) for Designer 2's MATCH: `phone-<phone>-cla308-tiny-<state>-<glass>[-1x].png`,
/// state `soft` (every cover a small copy), `mixed` (the middle sharp, the sides soft), `sharp`,
/// `none` (no copy: the notes square, as today).
extension PocketSnapshotTests {
    /// A cover with detail, so softness shows: four colours, thin diagonal lines and a ring, `side` px.
    static func detailCover(_ side: Int) -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let s = CGFloat(side), h = s / 2
        for (i, rgb) in [(0.85, 0.2, 0.15), (0.15, 0.45, 0.8), (0.95, 0.75, 0.2), (0.2, 0.6, 0.35)].enumerated() {
            c.setFillColor(CGColor(srgbRed: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1))
            c.fill(CGRect(x: CGFloat(i % 2) * h, y: CGFloat(i / 2) * h, width: h, height: h))
        }
        c.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        c.setLineWidth(s / 200)
        for k in stride(from: -s, to: s, by: s / 20) {
            c.move(to: CGPoint(x: k, y: 0))
            c.addLine(to: CGPoint(x: k + s, y: s))
        }
        c.strokePath()
        c.setLineWidth(s / 40)
        c.strokeEllipse(in: CGRect(x: s * 0.25, y: s * 0.25, width: s * 0.5, height: s * 0.5))
        return c.makeImage()
    }

    /// A cover in one flat colour of its own (from its ID), for the edge map.
    static func flatCover(_ id: String) -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // FNV-1a, so neighbour IDs ("c1", "c2") get far apart colours (CI on 848fc5c: a plain sum
        // gave two neighbour covers 116 and 117 levels, and their edge went unmapped). Each
        // channel 128-255, so even a cover's 12 % darker side edge is a step of 15+ levels.
        let n = id.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        c.setFillColor(CGColor(srgbRed: CGFloat(128 + (n & 127)) / 255, green: CGFloat(128 + ((n >> 7) & 127)) / 255,
                               blue: CGFloat(128 + ((n >> 14) & 127)) / 255, alpha: 1))
        c.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        return c.makeImage()
    }

    /// `image` drawn into `side` px with high quality, as `TinyCoverTier.scaled` makes the copy.
    static func scaled(_ image: CGImage, _ side: Int) -> CGImage? {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        c.interpolationQuality = .high
        c.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        return c.makeImage()
    }

    @Test func aCoverNotInMemoryDrawsItsSmallCopy() throws {
        let sharp = try #require(Self.detailCover(640))
        let soft = try #require(Self.scaled(sharp, CoverFlowTiny.side))
        let m = PocketMeasures.phone
        let states: [(String, Artwork)] = [
            ("soft", Artwork({ _ in nil }, soft: { _ in soft })),
            ("mixed", Artwork({ $0 == "c2" ? sharp : nil }, soft: { _ in soft })),
            ("sharp", Artwork({ _ in sharp }, soft: { _ in soft })),
            ("none", Artwork({ _ in nil })),
        ]
        for phone in Self.phones where phone.name != "16" {
            for glass in [ScreenGlass.white, .blue] {
                var s = flowLibrary()
                s.screenGlass = glass
                s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
                s.top.sel = 2
                var shots: [String: Snapshot] = [:]
                for (name, art) in states {
                    let tag = "cla308-tiny-\(name)-\(glass.rawValue.lowercased())"
                    shots[name] = try renderDark(s, phone, tag, artwork: art)
                    _ = try renderDark(s, phone, tag, artwork: art, scale: 1)
                }
                let soft = try #require(shots["soft"]), none = try #require(shots["none"]), sharpShot = try #require(shots["sharp"])
                // The middle cover's top left quarter: red in the copy and the real cover; the
                // notes square is blue-grey there.
                let p = listPoint(phone, x: 150 - m.flowSide / 4, y: m.flowTop + m.flowSide / 4 + 6)
                let a = soft.rgb(p.x, p.y), b = sharpShot.rgb(p.x, p.y), n = none.rgb(p.x, p.y)
                #expect(a.r > 150 && a.r - a.b > 60, "\(phone.name) \(glass) soft middle \(a)")
                #expect(b.r > 150 && b.r - b.b > 60, "\(phone.name) \(glass) sharp middle \(b)")
                #expect(n.b > n.r, "\(phone.name) \(glass) no copy: the notes square \(n)")
                // A side cover: the copy too, not the square.
                let side = listPoint(phone, x: 150 + m.flowSide / 2 + 20, y: m.flowTop + m.flowSide / 2)
                let sideColour = soft.rgb(side.x, side.y), sideNone = none.rgb(side.x, side.y)
                #expect(sideColour != sideNone, "\(phone.name) \(glass) side cover: copy \(sideColour), square \(sideNone)")
            }
        }
    }

    /// With every cover sharp the small copies under them change nothing (at most the cover's
    /// own edge pixels, where the copy under it adds to the edge's smoothing), and with no copy
    /// the strip is today's, pixel for pixel.
    @Test func theSmallCopyChangesNothingWhenTheRealCoverShowsOrThereIsNone() throws {
        let sharp = try #require(Self.detailCover(640))
        let soft = try #require(Self.scaled(sharp, CoverFlowTiny.side))
        let phone = Self.phones[2]
        var s = flowLibrary()
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
        s.top.sel = 2
        func bitmap(_ art: Artwork, _ name: String = "check") throws -> NSBitmapImageRep {
            try renderDark(s, phone, "cla308-tiny-\(name)", artwork: art).bitmap
        }
        func level(_ p: NSBitmapImageRep, _ x: Int, _ y: Int, _ q: NSBitmapImageRep, _ u: Int, _ v: Int) -> Int {
            let a = p.colorAt(x: x, y: y) ?? .clear, b = q.colorAt(x: u, y: v) ?? .clear
            return Int((max(abs(a.redComponent - b.redComponent), abs(a.greenComponent - b.greenComponent),
                            abs(a.blueComponent - b.blueComponent)) * 255).rounded())
        }
        /// Changed pixels (more than 2 levels) and the most levels; `edges` counts those on a
        /// cover's edge apart (`edge` true), `changed` then counts the others.
        func differs(_ p: NSBitmapImageRep, _ q: NSBitmapImageRep,
                     edge: (Int, Int) -> Bool = { _, _ in false }) -> (changed: Int, edges: Int, worst: Int, offWorst: Int) {
            var changed = 0, edges = 0, worst = 0, offWorst = 0
            for y in 0..<p.pixelsHigh {
                for x in 0..<p.pixelsWide {
                    let d = level(p, x, y, q, x, y)
                    if d > 2 { if edge(x, y) { edges += 1 } else { changed += 1; offWorst = max(offWorst, d) } }
                    worst = max(worst, d)
                }
            }
            return (changed, edges, worst, offWorst)
        }
        // CLA-371: the real covers came `softKept` and a little more ago: their fade has ended and
        // the strip's one redraw (`CoverSoftEnd`) has taken their small copies away. Before
        // CLA-371 the copies stayed at rest until the next update, and the reflection drew the
        // middle cover's top and bottom edge rows up to 61 levels darker (1,694 pixels).
        let fresh = Artwork({ _ in sharp }, loadedAt: { _ in Date.timeIntervalSinceReferenceDate - CoverSize.softKept - 0.1 },
                            soft: { _ in soft })
        let with = try bitmap(fresh, "check-fresh"), without = try bitmap(Artwork({ _ in sharp }), "check-sharp")
        let softOnly = try bitmap(Artwork({ _ in nil }, soft: { _ in soft }), "check-soft-only")
        // The covers' edges: each cover in one flat colour of its own, so every edge (to the
        // ground, to the next cover, of the reflection) is a step between neighbour pixels; the
        // reflection's fade is about 1 level a pixel. An edge pixel is within 2 pixels of a step.
        let flat = try bitmap(Artwork({ id in Self.flatCover(id) }), "check-flat")
        let w = flat.pixelsWide, h = flat.pixelsHigh
        var step = [Bool](repeating: false, count: w * h)
        for y in 0..<h {
            for x in 0..<w where (x + 1 < w && level(flat, x, y, flat, x + 1, y) > 8) || (y + 1 < h && level(flat, x, y, flat, x, y + 1) > 8) {
                step[y * w + x] = true
            }
        }
        func edge(_ x: Int, _ y: Int) -> Bool {
            for v in max(0, y - 2)...min(h - 1, y + 2) {
                for u in max(0, x - 2)...min(w - 1, x + 2) where step[v * w + u] { return true }
            }
            return false
        }
        let (changed, edges, worst, offWorst) = differs(with, without, edge: edge)
        // CI on 6b0d03a: 102,908 pixels changed, all in the reflections and the turned covers'
        // edges (the stacked copy doubled the reflection); not the copy alone (304,229 from it).
        // CI on 4532fed (one layer): 4,962 changed, all on the covers' 1 pixel edges, at most 55
        // levels: for the copy's 0.3 s (`CoverArt.softKept`) under a real cover that just came,
        // a half-covered edge pixel got the copy's coverage too (CLA-371, set #1285: 4,950, worst
        // 55). The copy is inset 1 pixel under a real cover, so the side edges have the real
        // cover's coverage only. The top and bottom edge rows (1,694 pixels, worst 61, set #1314)
        // came from the copy in the reflection; after `softKept` the copy is gone (CLA-371), so
        // no edge pixel may change.
        let vsSoft = differs(with, softOnly)
        print("CLA-308 part 1: fresh vs sharp \(changed) changed off the edges, \(edges) on the edges (worst \(worst)); fresh vs copy only \(vsSoft.changed) (worst \(vsSoft.worst)) of \(w * h)")
        // CI on a57975a: 12 pixels off the map, 3-4 levels: the middle cover's reflection side
        // edges where the reflection fades out, so the flat map's step there is under 8 levels.
        // Off the map no pixel may change more than 4 levels.
        #expect(offWorst <= 4, "sharp: \(changed) pixels changed off the covers' edges, up to \(offWorst) levels")
        #expect(edges == 0, "sharp: \(edges) edge pixels changed (CLA-371: none may)")
        #expect(worst <= 4, "sharp: a pixel changed \(worst) levels (at most 4)")
        #expect(try bitmap(Artwork({ _ in nil }, soft: { _ in nil })).representation(using: .png, properties: [:])
                == bitmap(Artwork({ _ in nil })).representation(using: .png, properties: [:]), "no copy: today's square")
    }

    /// CLA-371: inside the copy's 0.3 s (`softKept`) the strip draws as before this fix, byte
    /// for byte: as a copy that never goes (no arrival time known, so no redraw is planned). The
    /// edge rows drawn darker inside the fade stay as they were (Pro Max, 2x).
    @Test func insideTheCopysTimeTheStripIsAsBefore() throws {
        let sharp = try #require(Self.detailCover(640))
        let soft = try #require(Self.scaled(sharp, CoverFlowTiny.side))
        var s = flowLibrary()
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
        s.top.sel = 2
        func png(_ art: Artwork, _ name: String) throws -> Data? {
            try renderDark(s, Self.phones[2], "cla371-\(name)", artwork: art).bitmap.representation(using: .png, properties: [:])
        }
        let inside = Artwork({ _ in sharp }, loadedAt: { _ in Date.timeIntervalSinceReferenceDate }, soft: { _ in soft })
        let kept = Artwork({ _ in sharp }, loadedAt: { _ in nil }, soft: { _ in soft })
        #expect(try png(inside, "inside") == png(kept, "kept"), "inside the copy's time: not as before")
    }

    /// CLA-371: a cover whose small copy goes gets exactly one redraw, at its arrival plus
    /// `softKept`, and none after; with no end, or an end that has passed, none.
    @Test func theCopysEndIsOneRedraw() {
        let at = 1000.0
        let before = Date(timeIntervalSinceReferenceDate: at - 0.2)
        #expect(CoverSoftEnd(at: at).entries(from: before, mode: .normal) == [before, Date(timeIntervalSinceReferenceDate: at)])
        let after = Date(timeIntervalSinceReferenceDate: at + 0.01)
        #expect(CoverSoftEnd(at: at).entries(from: after, mode: .normal) == [after])
        #expect(CoverSoftEnd(at: nil).entries(from: before, mode: .normal) == [before])
    }

    /// CLA-371: the end is the drawn picture's arrival plus `softKept`, and `soft` gives the copy
    /// until then and nil from then on. A strip of 16 covers that all came at once plans one
    /// redraw per cover, no more.
    @Test func theCopyGoesAtItsEndAndEachCoverPlansOneRedraw() throws {
        let big = try #require(Self.detailCover(640))
        let soft = try #require(Self.scaled(big, CoverFlowTiny.side))
        let real = try #require(Self.detailCover(300))
        let came = 1000.0
        let art = Artwork({ $0.hasPrefix("l") ? real : nil }, loadedAt: { $0.hasPrefix("l") ? came : nil }, soft: { _ in soft })
        let end = try #require(CoverSize.softEnd("a", small: ["a": "s"], large: ["a": "l"], pixels: 600, drawn: real, in: art))
        #expect(end == came + CoverSize.softKept)
        #expect(CoverSize.soft("a", small: ["a": "s"], large: ["a": "l"], pixels: 600, drawn: real, in: art, now: end - 0.01) != nil)
        #expect(CoverSize.soft("a", small: ["a": "s"], large: ["a": "l"], pixels: 600, drawn: real, in: art, now: end) == nil)
        #expect(CoverSize.softEnd("a", small: ["a": "s"], large: ["a": "l"], pixels: 600, drawn: nil, in: art) == nil)
        let albums = (0..<16).map { "a\($0)" }
        let small = Dictionary(uniqueKeysWithValues: albums.map { ($0, "s" + $0) })
        let large = Dictionary(uniqueKeysWithValues: albums.map { ($0, "l" + $0) })
        let redraws = albums.map { id in
            CoverSoftEnd(at: CoverSize.softEnd(id, small: small, large: large, pixels: 600, drawn: real, in: art))
                .entries(from: Date(timeIntervalSinceReferenceDate: came), mode: .normal).count - 1
        }
        print("CLA-371: 16 covers that came at once plan \(redraws.reduce(0, +)) redraws, at most \(redraws.max() ?? 0) each")
        #expect(redraws.allSatisfy { $0 == 1 })
    }

    /// CLA-371: the copy's inset is only under a real cover. With no real cover yet, the copy
    /// draws as before the fix, byte for byte: `TodayCopyOnly` is that view as it was built
    /// (main f9e01c2). Drawn at a size and place off the pixel grid, so its edges are soft.
    @Test func theCopyOnlyLookIsAsBeforeTheEdgeFix() throws {
        let sharp = try #require(Self.detailCover(640))
        let soft = try #require(Self.scaled(sharp, CoverFlowTiny.side))
        func png(_ view: some View, scale: CGFloat) throws -> Data {
            let renderer = ImageRenderer(content: view.frame(width: 120.3, height: 120.3).padding(0.35).background(Color.white))
            renderer.scale = scale
            let image = try #require(renderer.cgImage)
            return try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        }
        for scale in [1.0, 2, 3] {
            let built = try png(CoverArt(image: nil, notesSize: 51, under: soft, softLayer: true), scale: scale)
            let today = try png(TodayCopyOnly(under: soft), scale: scale)
            #expect(built == today, "copy only at \(scale)x: not as before the fix")
        }
    }

    /// The copy-only branch of `CoverArt.body` as built on main f9e01c2 (before CLA-371).
    private struct TodayCopyOnly: View {
        let under: CGImage
        var body: some View {
            ZStack {
                Image(decorative: under, scale: 1).resizable().interpolation(.high).scaledToFill()
            }
            .compositingGroup()
            .transaction(value: Optional<ObjectIdentifier>.none) { $0.animation = CoverArt.softFade }
        }
    }

    /// CTO review of #983: the small copy stays under a real cover only for its fade (`softKept`),
    /// so the strip does not draw two pictures per cover long after the real one came. With no
    /// real cover drawn it always shows.
    @Test func theSmallCopyGoesOnceTheRealCoverHasFadedIn() throws {
        let big = try #require(Self.detailCover(640))
        let soft = try #require(Self.scaled(big, CoverFlowTiny.side))
        let real = try #require(Self.detailCover(300))
        let now = 1000.0
        func copy(drawn: CGImage?, since: Double?) -> CGImage? {
            let art = Artwork({ $0 == "l" ? drawn : nil }, loadedAt: { $0 == "l" ? since : now - 100 }, soft: { _ in soft })
            return CoverSize.soft("a", small: ["a": "s"], large: ["a": "l"], pixels: 600, drawn: drawn, in: art, now: now)
        }
        #expect(copy(drawn: nil, since: nil) != nil)  // no real cover: the copy
        #expect(copy(drawn: nil, since: now - 10) != nil)  // a real cover in memory but not drawn here
        #expect(copy(drawn: real, since: now - 0.1) != nil)  // the real one fades in over it
        #expect(copy(drawn: real, since: now - CoverSize.softKept - 0.01) == nil)  // faded in: the copy goes
        #expect(copy(drawn: real, since: nil) != nil)  // no arrival time known: it stays (never a blink)
        // Codex on #983: the time is the DRAWN picture's. Here the small cover "s" came long ago
        // but the large one that is drawn came just now: the copy stays under it.
        #expect(copy(drawn: real, since: now - 0.1) != nil)
        // A picture drawn that is not what the lookup gives (a kept older picture): it stays.
        let other = try #require(Self.detailCover(64))
        let art = Artwork({ $0 == "l" ? other : nil }, loadedAt: { _ in now - 100 }, soft: { _ in soft })
        #expect(CoverSize.soft("a", small: ["a": "s"], large: ["a": "l"], pixels: 600, drawn: real, in: art, now: now) != nil)
        let none = Artwork({ _ in nil }, soft: { _ in nil })
        #expect(CoverSize.soft("a", small: ["a": "s"], large: [:], pixels: 600, drawn: nil, in: none) == nil)
    }

    /// CTO review of #983: with the small copies on (`softLayer`) and no copy for a cover, a
    /// loaded cover, its reflection and its 1 pt edge draw exactly as before, for the default
    /// and the large picture (the small-to-large change shows the same two end pictures).
    @Test func aLoadedCoverWithNoCopyDrawsAsBefore() throws {
        for side in [300, 640] {
            let image = try #require(Self.detailCover(side))
            func png(_ softLayer: Bool) -> Data? {
                let art = CoverArt(image: image, notesSize: 51, softLayer: softLayer)
                let view = VStack(spacing: 0) {
                    art.frame(width: 120, height: 120).clipped()
                    art.reflection(side: 120, height: 40)
                    art.frame(width: 120, height: 120).frame(width: 1, height: 120, alignment: .trailing).clipped()
                }
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                return renderer.nsImage.flatMap { $0.tiffRepresentation }.flatMap { NSBitmapImageRep(data: $0) }?
                    .representation(using: .png, properties: [:])
            }
            let before = png(false), after = png(true)
            #expect(before != nil && before == after, "\(side) px: a loaded cover with no copy changed")
        }
    }
}

