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

    @Test func diagnosisCoverEdgeVariants() throws {
        let sharp = try #require(Self.detailCover(640))
        let soft = try #require(Self.scaled(sharp, CoverFlowTiny.side))
        let phone = Self.phones[2]
        var s = flowLibrary()
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
        s.top.sel = 2
        let names = ["as built", "no compositingGroup", "copy opacity 0", "copy inset 20 px", "no softFade transaction",
                     "no 0.5 pt border", "no drawingGroup (FlatLayer)", "no reflection"]
        for v in 0..<names.count {
            CoverArt.diag = v
            defer { CoverArt.diag = 0 }
            let fresh = Artwork({ _ in sharp }, loadedAt: { _ in Date.timeIntervalSinceReferenceDate }, soft: { _ in soft })
            let a = try rgba(renderDark(s, phone, "diag-\(v)-fresh", artwork: fresh).bitmap)
            let b = try rgba(renderDark(s, phone, "diag-\(v)-sharp", artwork: Artwork({ _ in sharp })).bitmap)
            var changed = 0, worst = 0, darker = 0
            var rows = [Int: Int](), cols = [Int: Int]()
            for y in 0..<a.h {
                for x in 0..<a.w {
                    let i = (y * a.w + x) * 4
                    let d = (0..<3).map { abs(Int(a.px[i + $0]) - Int(b.px[i + $0])) }.max()!
                    if d > 2 {
                        changed += 1; rows[y, default: 0] += 1; cols[x, default: 0] += 1
                        if Int(a.px[i]) + Int(a.px[i + 1]) + Int(a.px[i + 2]) < Int(b.px[i]) + Int(b.px[i + 1]) + Int(b.px[i + 2]) { darker += 1 }
                    }
                    worst = max(worst, d)
                }
            }
            let topRows = rows.sorted { $0.value > $1.value }.prefix(5).map { "\($0.key):\($0.value)" }
            let topCols = cols.sorted { $0.value > $1.value }.prefix(5).map { "\($0.key):\($0.value)" }
            print("CLA-371 diagnosis \(v) \(names[v]): \(changed) changed (\(darker) darker), worst \(worst); rows \(topRows); cols \(topCols)")
        }
    }
}
