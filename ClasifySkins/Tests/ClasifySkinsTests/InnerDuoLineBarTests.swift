import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1255 (Jason's BUILD OK 00:24 JST 12-24): the Duo's inner screen has the bar with the progress
/// line, as on a phone on its side, in place of the bar with the ring (spec
/// `duo/line-bar/spec.md`). Numbers are the spec's, in design points of the 951 x 669 layout:
/// bar 600 x 64 at x 175.5, y 572; cover 44 at x 185.5; song line x 241.5, 366 wide, y 584, 20
/// high; progress row x 241.5, 366 wide, y 608, 16 high; keys 44, 4 apart, 10 from the right.
/// The checks read the bar back from a real window (`NSView.cacheDisplay`), as the phone draws it.
/// MATCH pictures (1x and 3x) go to `SNAPSHOT_DIR/duo-inner-bar/duo-line-*`.
@Suite @MainActor struct InnerDuoLineBarTests {
    let bar = InnerBarSnapshotTests()
    var shots: InnerAlbumScreenSnapshotTests { bar.shots }
    static let size = InnerAlbumScreenSnapshotTests.duo
    static let left = 175.5, right = 775.5, top = 572.0, mid = 604.0, cover = 185.5 + 22
    static let words = 241.5, lineEnd = 241.5 + 366
    static let rowMid = 616.0, rowLeft = 241.5, rowRight = 241.5 + 366
    static let keys = [647.5, 695.5, 743.5]
    /// The pause mark's left bar (5.5 to 10.3 of its 24 box, drawn at 25) in the middle key.
    static let pauseBar = 695.5 - 12.5 + 5.5 * 25 / 24 + 0.8

    /// The whole Duo screen's bar, in a real window at 3x, read back.
    func window(_ s: AppState, _ what: String, time: Double? = nil) throws -> NSBitmapImageRep {
        let size = NSSize(width: Self.size.width, height: Self.size.height)
        let view = ZStack(alignment: .topLeading) {
            Color.black
            InnerBar(state: s, measures: .duo)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .environment(\.artwork, InnerAlbumScreenSnapshotTests.art)
        .environment(\.animationTime, time)
        .environment(\.reduceMotionOverride, false)  // the CI Mac has Reduce Motion on (CLA-394)
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = host
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 3, pixelsHigh: Int(size.height) * 3,
                                                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        if let image = rep.cgImage {
            let crop = CGRect(x: (Self.left - 12) * 3, y: (Self.top - 12) * 3, width: 624 * 3, height: 88 * 3)
            if let cut = image.cropping(to: crop) { bar.save(cut, "duo-line-window-\(what)@3x") }
        }
        return rep
    }

    /// The gray at design point (x, y) of a window read-back.
    func gray(_ b: NSBitmapImageRep, _ x: Double, _ y: Double) -> Int {
        guard let c = b.colorAt(x: Int((x * 3).rounded(.down)), y: Int((y * 3).rounded(.down)))?.usingColorSpace(.sRGB) else { return -1 }
        return Int(min(c.redComponent, c.greenComponent, c.blueComponent) * 255)
    }

    func brightest(_ b: NSBitmapImageRep, x: Double, y: Double, w: Double, h: Double) -> Int {
        var most = 0
        for py in stride(from: y, to: y + h, by: 1.0 / 3) {
            for px in stride(from: x, to: x + w, by: 1.0 / 3) { most = max(most, gray(b, px, py)) }
        }
        return most
    }

    func width(_ text: String, _ size: CGFloat, _ weight: NSFont.Weight) -> Double {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        return Double(ceil(NSAttributedString(string: text, attributes: [.font: font]).size().width))
    }

    /// The line's ends: after the time played and 8, to 8 before the time left.
    func line(_ played: String, _ left: String) -> (from: Double, to: Double) {
        (Self.rowLeft + width(played, 12, .medium) + 8, Self.rowRight - width(left, 12, .medium) - 8)
    }

    /// Pictures for the MATCH, the whole screen, 1x and 3x (`InnerBarSnapshotTests.render`).
    @discardableResult
    func pictures(_ s: AppState, _ what: String, fold: Double = 0, time: Double? = nil) throws -> NSBitmapImageRep {
        try bar.render(s, scale: 1, fold: fold, "duo-line-\(what)", time: time)
        return try bar.render(s, fold: fold, "duo-line-\(what)", time: time)
    }






}
