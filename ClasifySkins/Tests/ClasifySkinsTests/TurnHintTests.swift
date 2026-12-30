import AppKit
import ImageIO
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-163, card CE.1 (from BZ D): the turn hint's timeline and its look.
@Suite @MainActor struct TurnHintTests {

    /// 393: from 1.4 s the key presses itself every 7.2 s: down in 0.7 s, up at 3.0 s in 0.7 s.

    /// From 1.4 s the ⌘ is blue and the rings pulse from 0.15 to 1 every 2.4 s.

    /// 394: the person's own ⌘ key moves the key in 0.08 s, from where it is, and the loop
    /// does not come back.

    /// When the hint ends, all fades out in place in 0.5 s (Jason: "it shouldnt rise").

    /// The look at 3.6 s (the key down, the glow full), on a dark ground so the white words show.
}

/// CTO rule (21:06 JST 11-20): a new window gets snapshots of the real window. The turn hint's
/// window is clear, so each PNG comes twice: as the window draws (clear), and on a dark desktop.
@Suite @MainActor struct TurnHintWindowTests {
    private func check(at t: Double, press: TurnHint.Press? = nil, _ name: String) throws -> NSBitmapImageRep {
        let (panel, _) = TurnHintPanel.make(TurnHint(start: .now, press: press, fixed: t), frame: NSRect(origin: .zero, size: TurnHint.size))
        defer { panel.close() }
        #expect(panel.frame.size == TurnHint.size && !panel.isOpaque && panel.ignoresMouseEvents && !panel.hasShadow)
        let frame = try #require(panel.contentView?.superview ?? panel.contentView)
        let rep = try #require(frame.bitmapImageRepForCachingDisplay(in: frame.bounds))
        frame.cacheDisplay(in: frame.bounds, to: rep)
        let image = NSImage(size: TurnHint.size)
        image.addRepresentation(rep)
        let dark = NSImage(size: TurnHint.size, flipped: false) { rect in
            NSColor(red: 0.16, green: 0.2, blue: 0.28, alpha: 1).setFill()
            rect.fill()
            image.draw(in: rect)
            return true
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            let url = URL(fileURLWithPath: dir)
            if let png = rep.representation(using: .png, properties: [:]) {
                try png.write(to: url.appendingPathComponent(name + ".png"))
            }
            if let tiff = dark.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try png.write(to: url.appendingPathComponent(name + "-on-dark.png"))
            }
        }
        return rep
    }

    /// Clear round the key and the words: only they draw.


    /// 394: the person holds ⌘, so the key is down by their hand, at 1.0 s with no glow yet.
}

/// Jason (build 390): "the button press on the turn hint seemed not smooth". The key moved in
/// whole device pixels: 8 steps for its 4 pt at 2x, each held for several frames. These tests
/// draw one press of the key's loop at 60 fps and measure where the key is in each frame from
/// the pixels (the "command" label's centre of ink), not from the model: drawn by ImageRenderer
/// at 2x, and drawn by the real hint window (`TurnHintPanel`) into a 2x bitmap. Each frame of
/// the sink and the rise must move the key on: no step, no repeat. They also save the frames as
/// a GIF and the measures as a CSV for the designer.
@Suite @MainActor struct TurnHintMotionTests {
    /// One whole press: 1.4 s to 5.4 s (sink 0.7 s, down until 3.0 s, rise 0.7 s, rest).
    private let times = (0...240).map { 1.4 + Double($0) / 60 }

    /// One frame at `t` seconds by ImageRenderer, at 2x, on the dark desktop colour.
    private func rendered(_ t: Double) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: TurnHint(start: .now, fixed: t)
            .background(Color(red: 0.16, green: 0.2, blue: 0.28)))
        renderer.scale = 2
        return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
    }

    /// One frame at `t` seconds as the real hint window draws it, into a 2x bitmap.
    private func windowed(_ t: Double) throws -> NSBitmapImageRep {
        let (panel, _) = TurnHintPanel.make(TurnHint(start: .now, fixed: t), frame: NSRect(origin: .zero, size: TurnHint.size))
        defer { panel.close() }
        let view = try #require(panel.contentView)
        view.layoutSubtreeIfNeeded()
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 600, pixelsHigh: 300, bitsPerSample: 8,
                                                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                                bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = TurnHint.size
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep
    }

    /// The label's centre of ink, in points from the top: dark pixels on the key's white face.
    private func labelY(_ bitmap: NSBitmapImageRep) -> Double {
        let scale = Double(bitmap.pixelsWide) / TurnHint.size.width
        var weight = 0.0, sum = 0.0
        for py in Int(62 * scale)..<Int(83 * scale) {  // the label, up or down, and only the face round it
            for px in Int(115 * scale)..<Int(160 * scale) {  // the label's left part
                guard let c = bitmap.colorAt(x: px, y: py)?.usingColorSpace(.sRGB) else { continue }
                let ink = c.alphaComponent * max(0, 0.94 - (c.redComponent + c.greenComponent + c.blueComponent) / 3)
                weight += ink
                sum += ink * (Double(py) + 0.5)
            }
        }
        return weight > 0 ? sum / weight / scale : .nan
    }

    /// Checks one way of drawing, and saves its CSV (and GIF) as `name`.
    /// `share` is the part of the moving frames that must move the drawn key on; 1 is every frame.
    private func check(_ name: String, gif: Bool, share: Double = 1, _ draw: (Double) throws -> NSBitmapImageRep) throws {
        var rows = ["t,model_down_pt,measured_label_y_pt"]
        var measured: [Double] = []
        var images: [CGImage] = []
        for (n, t) in times.enumerated() {
            let bitmap = try draw(t)
            let y = labelY(bitmap)
            measured.append(y)
            rows.append(String(format: "%.4f,%.4f,%.4f", t, 4 * TurnHint.down(at: t, press: nil), y))
            if gif, n % 2 == 0, let image = bitmap.cgImage { images.append(image) }  // 30 fps for the GIF
        }
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            let url = URL(fileURLWithPath: dir)
            try rows.joined(separator: "\n").write(to: url.appendingPathComponent(name + ".csv"), atomically: true, encoding: .utf8)
            if gif { writeGIF(images, to: url.appendingPathComponent(name + ".gif")) }
        }
        print("\(name) measured label y (pt):", measured.map { String(format: "%.3f", $0) }.joined(separator: " "))
        // Each frame where the model moves the key 0.05 pt or more (the sink from 1.4 s, the
        // rise from 4.4 s) moves the drawn key on by at least a third of that.
        var moving = 0, moved = 0, stalled = false
        for n in 1..<times.count {
            let step = 4 * (TurnHint.down(at: times[n], press: nil) - TurnHint.down(at: times[n - 1], press: nil))
            guard abs(step) >= 0.05 else { continue }
            moving += 1
            let on = (measured[n] - measured[n - 1]) * (step > 0 ? 1 : -1) > abs(step) / 3
            if on { moved += 1 }
            if share == 1 {
                #expect(on, "\(name) frame \(n) at \(times[n]) s: model \(step) pt, drawn \(measured[n - 1]) -> \(measured[n])")
            } else {
                // Never two frames in a row with no move: whole-pixel steps hold for several.
                #expect(on || !stalled, "\(name) frame \(n) at \(times[n]) s: a second frame with no move")
            }
            stalled = !on
        }
        print("\(name): \(moved) of \(moving) moving frames move the drawn key on")
        #expect(Double(moved) >= share * Double(moving), "\(name): \(moved) of \(moving)")
        // Down, the key is 4 pt lower than up.
        #expect(abs(measured[60] - measured[0] - 4) < 0.25, "\(name): \(measured[0]) -> \(measured[60])")
    }



    private func writeGIF(_ images: [CGImage], to url: URL) {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, "com.compuserve.gif" as CFString, images.count, nil) else { return }
        CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for image in images {
            CGImageDestinationAddImage(destination, image, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1.0 / 30]] as CFDictionary)
        }
        CGImageDestinationFinalize(destination)
    }
}
