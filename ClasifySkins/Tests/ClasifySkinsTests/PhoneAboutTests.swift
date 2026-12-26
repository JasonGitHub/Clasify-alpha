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
    @Test func thePlacesAreTheSpecs() {
        let p = Layout(view: Self.phone, founder: false), pf = Layout(view: Self.phone, founder: true)
        let d = Layout(view: Self.duo, founder: false), df = Layout(view: Self.duo, founder: true)
        #expect(p.name == 19 && p.rows == 62 && p.gold == 0)
        #expect(pf.name == 17 && pf.gold == 41 && pf.rows == 80)
        #expect(d.name == 10 && d.rows == 46)
        #expect(df.name == 12 && df.gold == 36 && df.rows == 68.6)
        // 7 rows then Report a Problem; founders have 6 (no Wheel row).
        #expect(abs(p.report - (62 + 7 * 22.9)) < 0.001 && abs(pf.report - (80 + 6 * 22.9)) < 0.001)
        // The Duo founder screen: Model ends at the bottom edge.
        #expect(abs(df.rows + 6 * 22.9 - Self.duo) < 0.001)
    }

    /// Open: whole rows only. Stop 1: Report a Problem whole. Stop 2: the end group centered in the
    /// last screen, with the page ending at the view's bottom.
    @Test func theStopsShowWholeRowsAndCenterTheEnd() {
        for view in [Self.phone, Self.duo] {
            for founder in [false, true] {
                let l = Layout(view: view, founder: founder)
                #expect(l.wholeAtOpen(rowCount: founder ? 6 : 7), "\(view) \(founder)")
                #expect(l.stop(0) == 0)
                #expect(l.report + Layout.row <= l.stop(1) + view + 0.5 && l.report >= l.stop(1), "\(view) \(founder)")
                let above = l.cappy - l.stop(2), below = l.stop(2) + view - (l.cappy + Layout.endGroup)
                #expect(abs(above - below) < 0.001 || l.stop(2) == l.stop(1), "\(view) \(founder)")
                #expect(l.page == l.stop(2) + view && l.cappy >= view + 2)
            }
        }
        // On the phones the whole list shows at open, so stop 1 does not scroll.
        #expect(Layout(view: Self.phone, founder: false).stop(1) == 0)
        #expect(PhoneAbout.number(2481) == "2,481" && PhoneAbout.number(18) == "18")
        // The Duo scrolls by whole rows to show Report a Problem.
        let d = Layout(view: Self.duo, founder: false)
        #expect(d.stop(1) > 0 && ((d.stop(1) - d.rows) / Layout.row).rounded() * Layout.row + d.rows - d.stop(1) < 0.001)
    }
}

extension PocketSnapshotTests {
    /// The library with every count known (or none, with `known: false`).
    func aboutState(known: Bool = true, off: Int = 0, glass: ScreenGlass = .white) -> AppState {
        var s = phoneLibrary()
        s.stack = [Frame(screen: .main), Frame(screen: .settings), Frame(screen: .about)]
        s.top.off = off
        s.screenGlass = glass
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

    @Test func theIPhoneAboutRemakeAtRealSize() throws {
        let promax = try #require(Self.phones.last)
        let look = PhoneLook(size: promax.size, safe: promax.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let view = PocketMeasures.phone.screenHeight - 19
        func blue(_ p: [(Int, Int, Int)]) -> Int { p.filter { $0.2 > $0.0 + 60 && $0.2 > 150 }.count }
        func shape(_ p: [(Int, Int, Int)]) -> Int { p.filter { abs($0.0 - 0xcf) < 14 && abs($0.1 - 0xd8) < 14 && abs($0.2 - 0xe2) < 14 }.count }
        for glass in [ScreenGlass.white, .blue] {
            for scale in [1, 2] {
                let g = glass.rawValue.lowercased(), probe = glass == .white  // the Blue glass's tint is near the shape's grey
                // Known counts: blue numbers in the value column; no shape.
                let open = try renderAbout(aboutState(glass: glass), promax, "open-\(g)", scale: scale)
                let numbers = aboutValuePixels(open, look, view: view, row: 0, scale: scale)
                if probe { #expect(blue(numbers) > 0 && shape(numbers) == 0, "\(g) \(scale)x: Songs shows its number") }
                _ = try renderAbout(aboutState(off: AppState.aboutStatusStep, glass: glass), promax, "report-\(g)", scale: scale)
                _ = try renderAbout(aboutState(off: 2, glass: glass), promax, "end-\(g)", scale: scale)
                // Counts not known: the grey shape at the value's place, no number.
                let unknown = try renderAbout(aboutState(known: false, glass: glass), promax, "unknown-\(g)", scale: scale)
                for row in 0..<3 where probe {
                    let p = aboutValuePixels(unknown, look, view: view, row: row, scale: scale)
                    #expect(shape(p) > 0 && blue(p) == 0, "\(g) \(scale)x: row \(row) shows the shape")
                }
                // Version is known at once: its number, no shape.
                let version = aboutValuePixels(unknown, look, view: view, row: 3, scale: scale)
                if probe { #expect(blue(version) > 0 && shape(version) == 0) }
                // Halfway through the 0.2 s crossfade: both, each at half.
                let half = try renderAbout(aboutState(glass: glass), promax, "fade-half-\(g)", scale: scale, fade: 0.5)
                // Only the counts fade: Version stays whole, with no shape.
                let still = aboutValuePixels(half, look, view: view, row: 3, scale: scale)
                if probe { #expect(blue(still) > 0 && shape(still) == 0, "\(g) \(scale)x: Version does not fade") }
            }
        }
    }

    /// Designer 3's check: the scroll bar shows on About. A wheel step on the iPhone About sets
    /// `scrollUntil` (the reducer), so the bar shows at the report and the end stops; it is hidden
    /// at rest (`scrollUntil` back to 0) and before the 0.3 s wait after open.
    @Test func theIPhoneAboutScrollBarShowsOnAStepAndHidesAtRest() throws {
        let promax = try #require(Self.phones.last)
        let look = PhoneLook(size: promax.size, safe: promax.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let unit = look.screen.width / 300
        /// The bar's rows in the column 3 units from the screen's right edge, as units under the
        /// title bar (the bar's color is #5d6772).
        func bar(_ b: NSBitmapImageRep) -> [CGFloat] {
            let x = Int((look.screen.minX + 297 * unit).rounded(.down)), top = look.screen.minY + 19 * unit
            return stride(from: top, to: top + 270 * unit, by: 1).filter { y in
                let c = b.colorAt(x: x, y: Int(y))?.usingColorSpace(.sRGB) ?? .clear
                // Dark blue-grey, whatever the bitmap's color space: not white, not the blue
                // selection, not black.
                let r = c.redComponent * 255, g = c.greenComponent * 255, b = c.blueComponent * 255
                return r > 40 && r < 150 && b > r && b - r < 45 && g >= r - 5
            }.map { ($0 - top) / unit }
        }
        func barPixels(_ b: NSBitmapImageRep) -> Int { bar(b).count }
        let layout = PhoneAbout.Layout(view: PocketMeasures.phone.screenHeight - 19, founder: false)
        let length = (layout.view - 4) * layout.view / layout.page
        let deps = Dependencies(now: { 2000 }, random: { _ in 0 })
        var s = aboutState()
        _ = reduce(&s, .wheel(1), deps)
        #expect(s.top.off == AppState.aboutStatusStep && s.scrollUntil > 2000)
        _ = try renderAbout(s, promax, "report-bar-white", scale: 2, barReady: true)
        let report = try renderAbout(s, promax, "report-bar-white", scale: 1, barReady: true)
        _ = reduce(&s, .wheel(1), deps)
        #expect(s.top.off == s.aboutLastStep && s.scrollUntil > 2000)
        _ = try renderAbout(s, promax, "end-bar-white", scale: 2, barReady: true)
        let end = try renderAbout(s, promax, "end-bar-white", scale: 1, barReady: true)
        let early = try renderAbout(s, promax, "end-bar-early-white", scale: 1, barReady: false)
        s.scrollUntil = 0
        let rest = try renderAbout(s, promax, "end-rest-white", scale: 1, barReady: true)
        #expect(barPixels(report) > 0 && barPixels(end) > 0)
        // Its length is the view's part of the page, at the top at stop 1 (no scroll on the Pro
        // Max) and at the bottom at the end. Before the fix it filled the whole track.
        let top = bar(report), bottom = bar(end)
        #expect(abs(CGFloat(top.count) / unit - length) < 3, "bar length \(CGFloat(top.count) / unit), not \(length)")
        #expect((top.first ?? 0) < 4 && (top.last ?? 0) < length + 4)
        #expect(abs(CGFloat(bottom.count) / unit - length) < 3 && (bottom.last ?? 0) > layout.view - 4)
        #expect(barPixels(early) == 0 && barPixels(rest) == 0)
        #expect(!PhoneAbout.barShows(ready: true, scrollUntil: 0) && !PhoneAbout.barShows(ready: false, scrollUntil: 9))
    }

    /// The Duo front screen (206 pt view): open, Report a Problem selected, and the end.
    @Test func theIPhoneAboutRemakeOnTheDuoFrontScreen() throws {
        for (off, name) in [(0, "open"), (AppState.aboutStatusStep, "report"), (2, "end")] {
            for scale in [1, 2] {
                let s = onDuoOuter(aboutState(off: off))
                _ = try renderAbout(s, Self.duoOuter, "\(name)-white", scale: scale)
            }
        }
    }

    /// Part 3: the founder's gold line, with `founderEdition` forced on (tests only; off in the
    /// app). Pro Max: open mid-glint (1.4 s) and after it (3 s), Report a Problem, the end. Duo
    /// front: open, report, end. Founders have no Wheel row.
    @Test func theFounderGoldLineOnTheIPhoneAbout() throws {
        #expect(!AppState(platform: .phone).founderEdition)  // #1360: off until About opens with a "yes"
        #expect(PhoneAboutGold.glint(at: 0.5, openedAt: 0) == 0 && PhoneAboutGold.glint(at: 3, openedAt: 0) == 1)
        #expect(abs(PhoneAboutGold.glint(at: 1.4, openedAt: 0) - 0.5) < 0.01)
        let promax = try #require(Self.phones.last)
        let look = PhoneLook(size: promax.size, safe: promax.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let unit = look.screen.width / 300
        /// Gold pixels (red over blue by 60 or more) in the gold row, 41 to 63.9 under the title bar.
        func goldPixels(_ b: NSBitmapImageRep) -> Int {
            let xs = stride(from: look.screen.minX + 60 * unit, to: look.screen.minX + 240 * unit, by: 1)
            let ys = stride(from: look.screen.minY + (19 + 41) * unit, to: look.screen.minY + (19 + 63.9) * unit, by: 1)
            return xs.flatMap { x in ys.map { y in (x, y) } }.filter { x, y in
                let c = b.colorAt(x: Int(x), y: Int(y))?.usingColorSpace(.sRGB) ?? .clear
                return c.redComponent - c.blueComponent > 60.0 / 255
            }.count
        }
        let standard = try renderAbout(aboutState(), promax, "standard-probe-white", scale: 1)
        #expect(goldPixels(standard) == 0)
        try AppState.$founderEditionOn.withValue(true) {
            let s = aboutState()
            #expect(s.founderEdition && !PhoneAbout.rows(s).contains { $0.0 == "Wheel" })
            for scale in [1, 2] {
                let glint = try renderAbout(s, promax, "founder-open-glint-white", scale: scale, time: 1.4)
                let after = try renderAbout(s, promax, "founder-open-white", scale: scale, time: 3)
                if scale == 1 { #expect(goldPixels(glint) > 0 && goldPixels(after) > 0) }
                _ = try renderAbout(aboutState(off: AppState.aboutStatusStep), promax, "founder-report-white", scale: scale, time: 3)
                _ = try renderAbout(aboutState(off: 2), promax, "founder-end-white", scale: scale, time: 3)
                _ = try renderAbout(aboutState(glass: .blue), promax, "founder-open-blue", scale: scale, time: 3)
                for (off, name) in [(0, "open"), (AppState.aboutStatusStep, "report"), (2, "end")] {
                    _ = try renderAbout(onDuoOuter(aboutState(off: off)), Self.duoOuter, "founder-\(name)-white", scale: scale, time: 3)
                }
            }
        }
    }
}
