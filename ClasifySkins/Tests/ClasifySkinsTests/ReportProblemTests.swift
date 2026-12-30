import AppKit
import SwiftUI
import Testing

@testable import ClasifySkins

/// Card CG (CLA-166, changes 381-385): Help › Report a Problem, the form and the Thanks screen.
@Suite @MainActor struct ReportProblemTests {
    private func render(_ view: ReportProblem, _ name: String) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
        }
        return bitmap
    }

    private func blue(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) -> Bool {
        guard let c = bitmap.colorAt(x: x * 2, y: y * 2)?.usingColorSpace(.sRGB) else { return false }
        return c.blueComponent > c.redComponent + 0.3 && c.blueComponent > 0.6
    }


    /// The CTO on #367: the server answers 400 above 4000 code points after the trim, so the box
    /// stops at 4000 and a long report is never dropped.



    /// CG.3 (396): before activation, Write to Us shows in place of the form: no text box,
    /// the blue address, and Done, in the same 380 x 262.

    private func link(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) -> Bool {
        guard let c = bitmap.colorAt(x: x * 2, y: y * 2)?.usingColorSpace(.sRGB) else { return false }
        return c.blueComponent > 0.7 && c.redComponent < 0.35 && c.greenComponent < 0.6
    }
}

/// CTO 21:06 JST 11-20 (Jason's build 382): the real window is exactly the view, with no strip
/// under the buttons. Its snapshot shows the title bar with the macOS window buttons.
@Suite @MainActor struct ReportProblemWindowTests {
    private func check(_ content: ReportProblem, height: CGFloat, _ name: String) throws {
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
        ReportProblemPanel.configure(window, content)
        window.layoutIfNeeded()
        #expect(window.frame.size == CGSize(width: ReportProblem.width, height: height), "\(window.frame.size)")
        #expect(window.contentView?.frame.size == CGSize(width: ReportProblem.width, height: height))
        let frame = try #require(window.contentView?.superview)  // with the title bar and its buttons
        let rep = try #require(frame.bitmapImageRepForCachingDisplay(in: frame.bounds))
        frame.cacheDisplay(in: frame.bounds, to: rep)
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"], let png = rep.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
        }
        window.close()
    }


    /// CG.2 (395): from the form to Thanks, the window keeps its place and its size.

    /// CG.3 (396): the window that opens follows the activation: the form when activated,
    /// Write to Us before. Its snapshot is the real window, title bar included.

}
