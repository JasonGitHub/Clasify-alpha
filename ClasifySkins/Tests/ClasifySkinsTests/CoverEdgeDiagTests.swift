import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// DIAGNOSIS ONLY (do not merge): CLA-371's remaining 1,694 edge pixels, per variant.
extension PocketSnapshotTests {
    private func rgba(_ rep: NSBitmapImageRep) -> (w: Int, h: Int, px: [UInt8]) {
        let cg = rep.cgImage!
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        px.withUnsafeMutableBytes { raw in
            let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        return (w, h, px)
    }

    private func diff(_ a: (w: Int, h: Int, px: [UInt8]), _ b: (w: Int, h: Int, px: [UInt8]), below: Int = 0) -> (changed: Int, worst: Int, rows: [String]) {
        var changed = 0, worst = 0
        var rows = [Int: Int]()
        for y in below..<a.h {
            for x in 0..<a.w {
                let i = (y * a.w + x) * 4
                let d = (0..<3).map { abs(Int(a.px[i + $0]) - Int(b.px[i + $0])) }.max()!
                if d > 2 { changed += 1; rows[y, default: 0] += 1 }
                worst = max(worst, d)
            }
        }
        return (changed, worst, rows.sorted { $0.value > $1.value }.prefix(4).map { "\($0.key):\($0.value)" })
    }

    @Test func diagnosisCoverEdgeVariants() throws {
        let sharp = try #require(Self.detailCover(640))
        let soft = try #require(Self.scaled(sharp, CoverFlowTiny.side))
        let phone = Self.phones[2]
        var s = flowLibrary()
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
        s.top.sel = 2
        let fresh = Artwork({ _ in sharp }, loadedAt: { _ in Date.timeIntervalSinceReferenceDate }, soft: { _ in soft })
        func render(_ v: Int, _ fade: Double, _ art: Artwork, _ name: String) throws -> (w: Int, h: Int, px: [UInt8]) {
            CoverArt.diag = v
            CoverArt.diagFade = fade
            defer { CoverArt.diag = 0; CoverArt.diagFade = 1 }
            return try rgba(renderDark(s, phone, "diag3-\(v)-\(name)", artwork: art).bitmap)
        }
        let names = [0: "as built", 8: "copy hidden in the reflection only", 9: "copy hidden in the cover only",
                     10: "reflection flattened on its own", 11: "border 1 pt (2 px at 2x)"]
        let fades = [0.0, 0.25, 0.5, 0.75]
        var today = [Double: (w: Int, h: Int, px: [UInt8])]()
        for f in fades { today[f] = try render(0, f, fresh, "fade\(Int(f * 100))") }
        for v in [0, 8, 9, 10, 11] {
            let a = try render(v, 1, fresh, "fresh"), b = try render(v, 1, Artwork({ _ in sharp }), "sharp")
            let d = diff(a, b)
            var line = "CLA-371 diagnosis 3, \(v) \(names[v]!): fresh vs sharp \(d.changed) changed, worst \(d.worst), rows \(d.rows)"
            for f in fades {
                let frame = try v == 0 ? today[f]! : render(v, f, fresh, "fade\(Int(f * 100))")
                let all = diff(frame, today[f]!), refl = diff(frame, today[f]!, below: 721)
                line += "; fade \(f) vs today \(all.changed) changed (worst \(all.worst)), reflection \(refl.changed) (worst \(refl.worst))"
            }
            print(line)
        }
    }
}
