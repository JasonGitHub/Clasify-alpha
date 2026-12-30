import AppKit
import SwiftUI
import Testing

@testable import ClasifySkins

/// GitHub #1244 (Jason 17:04 JST 12-23: "music note isn't drawn in one shape"): the note on a
/// cover with no picture is one outline, the spec's (design-review/iphone-cx/sideways/no-cover):
/// each stem's right edge runs into its head with no step. The drawn ink is compared with that
/// outline, drawn alone, pixel by pixel: only pixels fully inside or fully outside the outline
/// count, so edge smoothing does not. The album screen keeps its dark square and its note at
/// white 62 % (Jason's BUILD OK, 21:29 JST 12-23).
@Suite @MainActor struct NoCoverNoteTests {
    static let scale = 3

    /// The spec's path "M7.6 4.8 20.4 1.9V16.2A3.1 3.1 0 1 1 18.6 13.386V5.708L9.4 7.792V18.2A3.1
    /// 3.1 0 1 1 7.6 15.386Z" in its 24 x 24 box. Each arc: from the stem's right edge (angle 0)
    /// the long way round to its left edge, 1.3 left of the head's middle.
    static var outline: Path {
        let end = Angle.radians(-acos(1.3 / 3.1))
        var p = Path()
        p.move(to: CGPoint(x: 7.6, y: 4.8))
        p.addLine(to: CGPoint(x: 20.4, y: 1.9))
        p.addLine(to: CGPoint(x: 20.4, y: 16.2))
        p.addArc(center: CGPoint(x: 17.3, y: 16.2), radius: 3.1, startAngle: .zero, endAngle: end, clockwise: false)
        p.addLine(to: CGPoint(x: 18.6, y: 5.708))
        p.addLine(to: CGPoint(x: 9.4, y: 7.792))
        p.addLine(to: CGPoint(x: 9.4, y: 18.2))
        p.addArc(center: CGPoint(x: 6.3, y: 18.2), radius: 3.1, startAngle: .zero, endAngle: end, clockwise: false)
        p.closeSubpath()
        return p
    }

    /// The view at `size` points and 3x, as sRGB bytes R, G, B, A.
    func bytes(_ view: some View, _ size: CGSize, _ name: String) throws -> [UInt8] {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = CGFloat(Self.scale)
        let image = try #require(renderer.cgImage, "\(name): no picture")
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("no-cover-\(name).png"))
        }
        let (w, h) = (Int(size.width) * Self.scale, Int(size.height) * Self.scale)
        return try #require(K3DRimTests.rgba(image, w, h))
    }

    /// The outline alone, white on black, in a box of `box` points centered in `size`.
    func reference(_ size: CGSize, box: CGFloat, _ name: String) throws -> [UInt8] {
        let k = box / 24
        let view = ZStack {
            Color.black
            Self.outline.applying(CGAffineTransform(scaleX: k, y: k)).fill(Color.white).frame(width: box, height: box)
        }
        return try bytes(view, size, "\(name)-outline")
    }

    /// The view in a real window (`NSHostingView`, `cacheDisplay`), at the window's own scale,
    /// as sRGB bytes R, G, B, A; and that scale.
    func windowBytes(_ view: some View, _ size: CGSize, _ name: String) throws -> (bytes: [UInt8], scale: Int) {
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.frame = CGRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds), "\(name): no window picture")
        host.cacheDisplay(in: host.bounds, to: rep)
        window.close()
        let srgb = try #require(rep.converting(to: .sRGB, renderingIntent: .default), "\(name): no sRGB copy")
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let png = srgb.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("no-cover-\(name)-window.png"))
        }
        let image = try #require(srgb.cgImage, "\(name): no image")
        return (try #require(K3DRimTests.rgba(image, image.width, image.height)), image.width / Int(size.width))
    }

    /// Pixels fully in the outline (`want` at 250 or more) where `ink` says no, and fully out of
    /// it (5 or less) where `ink` says yes. `ink(i, inside)`: is pixel `i` (its byte place) ink.
    func misses(_ want: [UInt8], ink: (Int, Bool) -> Bool) -> (misses: Int, checked: Int, sample: String) {
        var misses = 0, checked = 0, sample = ""
        for i in stride(from: 0, to: want.count, by: 4) {
            let inside = want[i] >= 250, outside = want[i] <= 5
            guard inside || outside else { continue }
            checked += 1
            if ink(i, inside) != inside {
                misses += 1
                if sample.isEmpty { sample = "pixel \(i / 4), inside \(inside)" }
            }
        }
        return (misses, checked, sample)
    }

    /// The note at white 62 % over the bare square: on a pixel fully inside, each channel is the
    /// bare one lifted 62 % of the way to white; fully outside, it is the bare one. A step at a
    /// stem (a head too small or too far out) leaves whole pixels on the wrong side.
    static func blendInk(_ drawn: [UInt8], _ bare: [UInt8], tolerance: Int) -> (Int, Bool) -> Bool {
        { i, _ in
            (0..<3).allSatisfy { c in
                let b = Double(bare[i + c]), want = b + (255 - b) * 0.62
                return abs(Double(drawn[i + c]) - want) <= Double(tolerance)
            }
        }
    }

    /// The album screen's empty cover (spec: the dark square as built, the note white 62 % in a
    /// box 31 % of the side): every pixel inside the outline is the 62 % blend, and every pixel
    /// outside it is the bare square.

    /// The same cover in a real window, at the Mac's own scale: the note on screen is one shape.

    /// The no-albums message cover: the same note, 31 % of the side, white 62 %. Its small shadow
    /// (0.5 point, 1 down) darkens some pixels, so here inside means lifted at least half the way,
    /// and outside means not lifted.

    /// #1244 part b (the main app, Jason's own OK): the cover placeholder (`CoverArt`) and the
    /// message mark draw the same outline; their sizes, colors and places stay. Drawn here at a
    /// 240 point box, so a head 0.1 unit smaller (the old 3.0) shows as a ring of whole pixels.
}

/// #1244: pictures for the design check of an album with no cover on the album screen: the
/// middle album (4) has none. Saved as `duo-inner-no-cover-<what>.png` at 3x: the strip with the
/// bar, and the open album.
@Suite @MainActor struct NoCoverScenePictures {
    static let art = Artwork { $0 == "c4" ? nil : PocketSnapshotTests.flatCover($0) }

}
