import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1312: the iPhone About remake (Jason's BUILD OK 17:29 JST 12-24, mock version
/// 1798100942-f697). Its places come from the mock; its pictures go to `SNAPSHOT_DIR` as
/// `about-remake-<phone>-<state>-<glass>@<scale>x.png`, at 1x and 2x, for Designer 3's MATCH.
@Suite struct PhoneAboutLayoutTests {
    typealias Layout = PhoneAbout.Layout
    static let phone: CGFloat = 284.5 - 19, duo: CGFloat = 206

    /// The spec's tops: Pro Max name 19 and first row 62 (founder 17, gold 41, rows 80); Duo front
    /// name 10 and rows 46 (founder 12, gold 36, rows 68.6).

    /// Open: whole rows only. Stop 1: Report a Problem whole. Stop 2: the end group centered in the
    /// last screen, with the page ending at the view's bottom.
}

extension PocketSnapshotTests {
    /// The library with every count known (or none, with `known: false`).
    func aboutState(known: Bool = true, off: Int = 0, glass: ScreenGlass = .white) -> AppState {
        var s = phoneLibrary()
        s.stack = [Frame(screen: .main), Frame(screen: .settings), Frame(screen: .about)]
        s.top.off = off
        s.phoneLook = glass
        s.library.append(Playlist(id: s.shuffleTarget, name: "", tracks: s.library[0].tracks))
        s.loadedTracks.insert(s.shuffleTarget)
        if !known { s.loadedTracks = []; s.playlistsLoaded = false }
        return s
    }

    /// The phone at `scale`, as the person sees it; the PNG goes to `SNAPSHOT_DIR`.
    func renderAbout(_ state: AppState, _ phone: Phone, _ name: String, scale: Int, fade: Double? = nil,
                     barReady: Bool? = nil, time: Double = 1) throws -> NSBitmapImageRep {
        let skin = PocketSkin(state: state, interactive: false, phone: true)
            .environment(\.phoneSafeArea, phone.safe)
            .environment(\.animationTime, time)
            .environment(\.aboutCountsFade, fade)
            .environment(\.aboutBarReady, barReady)
            .frame(width: phone.size.width, height: phone.size.height)
        let renderer = ImageRenderer(content: skin)
        renderer.scale = CGFloat(scale)
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
           let png = bitmap.representation(using: .png, properties: [:]) {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("about-remake-\(phone.name)-\(name)@\(scale)x.png"))
        }
        return bitmap
    }

    /// The pixels of the value column of About row `i` (0 = Songs) at stop 0, as (r, g, b).
    func aboutValuePixels(_ bitmap: NSBitmapImageRep, _ look: PhoneLook, view: CGFloat, row i: Int, scale: Int) -> [(Int, Int, Int)] {
        let unit = look.screen.width / 300, layout = PhoneAbout.Layout(view: view, founder: false)
        let top = look.screen.minY + (19 + layout.rows + CGFloat(i) * 22.9) * unit
        let xs = stride(from: look.screen.minX + 250 * unit, to: look.screen.minX + 284 * unit, by: 1)
        let ys = stride(from: top + 6 * unit, to: top + 17 * unit, by: 1)
        return xs.flatMap { x in
            ys.map { y in
                let c = bitmap.colorAt(x: Int(x) * scale, y: Int(y) * scale)?.usingColorSpace(.sRGB) ?? .clear
                return (Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
            }
        }
    }


    /// Designer 3's check: the scroll bar shows on About. A wheel step on the iPhone About sets
    /// `scrollUntil` (the reducer), so the bar shows at the report and the end stops; it is hidden
    /// at rest (`scrollUntil` back to 0) and before the 0.3 s wait after open.

    /// The Duo front screen (206 pt view): open, Report a Problem selected, and the end.

    /// Part 3: the founder's gold line, with `founderEdition` forced on (tests only; off in the
    /// app). Pro Max: open mid-glint (1.4 s) and after it (3 s), Report a Problem, the end. Duo
    /// front: open, report, end. Founders have no Wheel row.
}
