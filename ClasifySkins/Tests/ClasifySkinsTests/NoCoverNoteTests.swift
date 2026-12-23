import AppKit
import SwiftUI
import Testing

@testable import ClasifySkins

/// GitHub #1244 (Jason 17:04 JST 12-23: "music note isn't drawn in one shape"): the note on a
/// cover with no picture is one outline, the spec's (design-review/iphone-cx/sideways/no-cover):
/// each stem's right edge runs into its head with no step. The drawn ink is compared with that
/// outline, drawn alone, pixel by pixel at 3x: only pixels fully inside or fully outside the
/// outline count, so edge smoothing does not.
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

    /// Pixels fully in the outline that are not white ink, and fully out of it that are.
    func misses(_ drawn: [UInt8], _ want: [UInt8]) -> (misses: Int, checked: Int, sample: String) {
        var misses = 0, checked = 0, sample = ""
        for i in stride(from: 0, to: want.count, by: 4) {
            let inside = want[i] >= 250, outside = want[i] <= 5
            guard inside || outside else { continue }
            checked += 1
            let ink = drawn[i] >= 250 && drawn[i + 1] >= 250 && drawn[i + 2] >= 250
            if ink != inside {
                misses += 1
                if sample.isEmpty { sample = "pixel \(i / 4): \(drawn[i]), \(drawn[i + 1]), \(drawn[i + 2]), inside \(inside)" }
            }
        }
        return (misses, checked, sample)
    }

    /// The album screen's empty cover (spec: the main app's light square, an opaque white note,
    /// box 31.6 % of the side): the note is the outline, and the square runs #d5dee8 to #a9b8c8.
    @Test func theAlbumScreensEmptyCoverDrawsTheNoteAsOneOutline() throws {
        let side: CGFloat = 450, size = CGSize(width: side, height: side)
        let drawn = try bytes(InnerEmptyCover(side: side), size, "album-screen")
        let want = try reference(size, box: side * 0.316, "album-screen")
        let r = misses(drawn, want)
        print("#1244 album screen note: \(r.misses) of \(r.checked) pixels off; \(r.sample)")
        #expect(r.misses <= r.checked / 1000, "\(r.misses) of \(r.checked) off: \(r.sample)")
        let w = Int(side) * Self.scale, h = w
        let top = Array(drawn[(2 * w + w / 2) * 4..<(2 * w + w / 2) * 4 + 3])
        let bottom = Array(drawn[((h - 3) * w + w / 2) * 4..<((h - 3) * w + w / 2) * 4 + 3])
        #expect(zip(top, [0xd5, 0xde, 0xe8]).allSatisfy { abs(Int($0) - $1) <= 3 }, "top \(top)")
        #expect(zip(bottom, [0xa9, 0xb8, 0xc8]).allSatisfy { abs(Int($0) - $1) <= 3 }, "bottom \(bottom)")
    }

    /// The no-albums message cover: the same square and the same opaque note, 31.6 % of the side.
    @Test func theMessageCoverDrawsTheSameNote() throws {
        let side: CGFloat = 340, size = CGSize(width: side, height: side)
        let drawn = try bytes(InnerMessageCover(mark: .notes, side: side), size, "message")
        let want = try reference(size, box: side * 0.316, "message")
        let r = misses(drawn, want)
        print("#1244 message cover note: \(r.misses) of \(r.checked) pixels off; \(r.sample)")
        #expect(r.misses <= r.checked / 1000, "\(r.misses) of \(r.checked) off: \(r.sample)")
    }

    /// #1244 part b (the main app, Jason's own OK): the cover placeholder (`CoverArt`) and the
    /// message mark draw the same outline; their sizes, colors and places stay. Drawn here at a
    /// 240 point box, so a head 0.1 unit smaller (the old 3.0) shows as a ring of whole pixels.
    @Test func theMainAppsPlaceholderAndMessageMarkDrawTheSameOutline() throws {
        let size = CGSize(width: 400, height: 400)
        let drawn = try bytes(CoverArt(image: nil, notesSize: 240), size, "main-app")
        let want = try reference(size, box: 240, "main-app")
        let r = misses(drawn, want)
        print("#1244 main app note: \(r.misses) of \(r.checked) pixels off; \(r.sample)")
        #expect(r.misses <= r.checked / 1000, "\(r.misses) of \(r.checked) off: \(r.sample)")
        #expect(MessageMarkShape.units(.note) == Icon.note.fill)
    }
}
