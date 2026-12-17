import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-359 (TRY, measurement only, not for merge): the watch card's cover is soft. Compare JPEG and
/// HEIC for the inline thumbnail at the same bytes (1300 and 2000), sides 72-120, on a normal, a
/// detailed (noise) and a photo-like cover. Quality = PSNR at 100 px (the watch's 50 points at 2x)
/// against the source scaled straight to 100 px. Pictures: `cla359-*` in `SNAPSHOT_DIR`.
@Suite struct LockThumbFormatTests {
    /// A photo-like cover: a soft sky gradient, a dark figure, a bright face-sized oval, hair-like
    /// strokes and a little grain (no real cover is used).
    static func photo(side: Int) -> CGImage? {
        let big = 1200
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let c = CGContext(data: nil, width: big, height: big, bitsPerComponent: 8, bytesPerRow: big * 4, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let gradient = CGGradient(colorsSpace: space, colors: [CGColor(srgbRed: 0.85, green: 0.2, blue: 0.25, alpha: 1),
                                                                    CGColor(srgbRed: 0.1, green: 0.05, blue: 0.1, alpha: 1)] as CFArray,
                                        locations: [0, 1])
        else { return nil }
        c.drawLinearGradient(gradient, start: CGPoint(x: 0, y: big), end: CGPoint(x: big, y: 0), options: [])
        c.setFillColor(CGColor(srgbRed: 0.05, green: 0.05, blue: 0.06, alpha: 1))
        c.fillEllipse(in: CGRect(x: 250, y: -200, width: 700, height: 900))
        c.setFillColor(CGColor(srgbRed: 0.93, green: 0.78, blue: 0.68, alpha: 1))
        c.fillEllipse(in: CGRect(x: 430, y: 520, width: 330, height: 420))
        c.setStrokeColor(CGColor(srgbRed: 0.02, green: 0.02, blue: 0.02, alpha: 0.85))
        for i in 0..<60 {
            c.setLineWidth(CGFloat(3 + i % 5))
            c.move(to: CGPoint(x: 380 + i * 8, y: 1000))
            c.addCurve(to: CGPoint(x: 330 + i * 9, y: 450), control1: CGPoint(x: 300 + i * 5, y: 900),
                       control2: CGPoint(x: 460 + i * 6, y: 650))
            c.strokePath()
        }
        c.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.9))
        c.fill(CGRect(x: 80, y: 1050, width: 520, height: 70))  // a title band, like printed letters
        if let bytes = c.data?.assumingMemoryBound(to: UInt8.self) {
            var seed: UInt64 = 7
            for i in stride(from: 0, to: big * big * 4, by: 4) {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1
                let n = Int(seed >> 59) - 16
                for k in 0..<3 { bytes[i + k] = UInt8(clamping: Int(bytes[i + k]) + n / 2) }
            }
        }
        guard let source = c.makeImage() else { return nil }
        return LockCardContent.scaled(source, side: side)
    }

    static func encode(_ image: CGImage, type: String, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, type as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }

    static func rgb(_ image: CGImage, side: Int) -> [UInt8]? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        c.interpolationQuality = .high
        c.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let p = c.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        return Array(UnsafeBufferPointer(start: p, count: side * side * 4))
    }

    static func decode(_ data: Data) -> CGImage? {
        guard let s = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(s, 0, nil)
    }

    /// PSNR (dB) at 100 px of `data` against `reference` (already 100 px).
    static func psnr(_ data: Data, _ reference: [UInt8]) -> Double? {
        guard let image = decode(data), let a = rgb(image, side: 100) else { return nil }
        var sum = 0.0, n = 0.0
        for i in 0..<a.count where i % 4 != 3 {
            let d = Double(a[i]) - Double(reference[i]); sum += d * d; n += 1
        }
        return 10 * log10(255 * 255 / max(sum / n, 1e-9))
    }

    struct Best { let side: Int; let quality: Double; let data: Data; let psnr: Double }

    /// For each side, the highest quality (steps of 0.05) under `budget`; the best PSNR of all sides.
    static func best(_ source: CGImage, type: String, budget: Int, reference: [UInt8]) -> (Best?, [String]) {
        var best: Best?, rows: [String] = []
        for side in [72, 84, 96, 100, 120] {
            guard let small = LockCardContent.scaled(source, side: side) else { continue }
            var pick: (Double, Data)?
            for step in stride(from: 19, through: 0, by: -1) {
                let q = Double(step) * 0.05
                if let d = encode(small, type: type, quality: q), d.count <= budget { pick = (q, d); break }
            }
            guard let (q, d) = pick, let p = psnr(d, reference) else { rows.append("\(side) px: none fits"); continue }
            rows.append(String(format: "%d px q%.2f %d B %.1f dB", side, q, d.count, p))
            if best.map({ p > $0.psnr }) ?? true { best = Best(side: side, quality: q, data: d, psnr: p) }
        }
        return (best, rows)
    }

    static func cover(_ name: String) -> CGImage? {
        switch name {
        case "normal": LockThumbTests.picture(side: 640)
        case "detailed": LockThumbFitTests.noise(side: 640)
        default: photo(side: 640)
        }
    }

    @MainActor @Test func jpegAgainstHeicAtTheSameBytes() throws {
        // Can HEIC encode here at all, and how long does one cover take?
        let probe = try #require(Self.photo(side: 100))
        let t0 = Date()
        let heic = Self.encode(probe, type: "public.heic", quality: 0.5)
        let ms = Date().timeIntervalSince(t0) * 1000
        let t1 = Date()
        _ = Self.encode(probe, type: "public.jpeg", quality: 0.5)
        print(String(format: "CLA-359 encode: heic %@ in %.1f ms, jpeg in %.1f ms (100 px, q0.5, macOS CI)",
                     heic.map { "\($0.count) B" } ?? "FAILED", ms, Date().timeIntervalSince(t1) * 1000))
        // The fixed overhead: one flat 16 px picture at quality 0.
        if let flat = LockCardContent.scaled(probe, side: 16) {
            print("CLA-359 overhead 16 px q0: jpeg \(Self.encode(flat, type: "public.jpeg", quality: 0)?.count ?? -1) B, heic \(Self.encode(flat, type: "public.heic", quality: 0)?.count ?? -1) B")
        }
        // Room in the 4 KB: the state with three 160-byte texts and no cover.
        let long = String(repeating: "a", count: 200)
        let empty = LockCardContent(title: long, artist: long, album: long, position: 9999, count: 9999, playing: true,
                                    elapsed: 1234.5, duration: 4321.5, at: Date(), cover: nil, coverFile: "lock-cover-0123456789abcdef.jpg",
                                    screen: .blue)
        print("CLA-359 state with no cover, longest texts: \(try JSONEncoder().encode(empty).count) B of 4096")

        for name in ["normal", "detailed", "photo"] {
            let source = try #require(Self.cover(name))
            let scaled = try #require(LockCardContent.scaled(source, side: 100))
            let reference = try #require(Self.rgb(scaled, side: 100))
            let built = try #require(LockCardContent.thumbnail(of: source))
            print(String(format: "CLA-359 %@ built: %d B, %d px, %.1f dB", name, built.count,
                         Self.decode(built)?.width ?? 0, Self.psnr(built, reference) ?? -1))
            var shots: [(String, Data)] = [("built", built)]
            for budget in [1300, 2000] {
                for (label, type) in [("jpeg", "public.jpeg"), ("heic", "public.heic")] {
                    let (best, rows) = Self.best(source, type: type, budget: budget, reference: reference)
                    print("CLA-359 \(name) \(label) <= \(budget) B: " + rows.joined(separator: " | "))
                    if let best {
                        print(String(format: "CLA-359 %@ %@ <= %d B BEST: %d px q%.2f %d B %.1f dB", name, label, budget,
                                     best.side, best.quality, best.data.count, best.psnr))
                        shots.append(("\(label)-\(budget)", best.data))
                    }
                }
            }
            try Self.save(name: name, shots: shots)
        }
    }

    /// The 45 mm watch card for each version, side by side, at 1x and 2x.
    @MainActor static func save(name: String, shots: [(String, Data)]) throws {
        let canvas = CGSize(width: 184, height: 80.5)
        for scale in [2, 1] {
            let row = HStack(spacing: 6) {
                ForEach(Array(shots.enumerated()), id: \.offset) { _, shot in
                    LockWatchCard(content: LockCardContent(title: shot.0, artist: "\(shot.1.count) bytes", album: name,
                                                           position: 1, count: 1, playing: true, elapsed: 0, duration: 200,
                                                           at: Date(timeIntervalSinceReferenceDate: 0), cover: shot.1))
                        .frame(width: canvas.width, height: canvas.height)
                }
            }
            .padding(6).background(Color.white)
            let renderer = ImageRenderer(content: row)
            renderer.scale = CGFloat(scale)
            guard let image = renderer.cgImage else { continue }
            if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
               let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("cla359-\(name)\(scale == 1 ? "-1x" : "").png"))
            }
        }
    }
}
