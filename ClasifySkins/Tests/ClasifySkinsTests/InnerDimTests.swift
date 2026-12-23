import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-402 (Codex on the first build's set): the album screen, drawn by the phone skin in place
/// of the phone body, takes the same Brightness dim (CLA-360) and Keep Screen On dark look
/// (CLA-226, `LockDim`) as the upright phone's screen. Pictures `phone-inner-<what>.png`.
@Suite @MainActor struct InnerDimTests {
    let host = InnerHostSnapshotTests()
    let shots = InnerAlbumScreenSnapshotTests()

    /// The middle cover's pixel: the saved sRGB bytes (`srgb` true, which the dark look's formula
    /// maps; `rgb` reads them through `NSColor`, higher, CI on 41989bb: 146 as 161) or
    /// in the picture's own color space, where the dim's black is blended (Codex on #1223, as
    /// `BrightnessSnapshotTests.own`).
    func middle(_ s: AppState, _ name: String, srgb: Bool = true) throws -> (r: Int, g: Int, b: Int) {
        let m = InnerMeasures.duo
        let shot = try host.render(s, InnerAlbumScreenSnapshotTests.duo, name)
        if srgb { return shots.raw(shot, m.center, m.top + m.side / 2) }
        let k = Double(InnerAlbumScreenSnapshotTests.scale)
        let c = shot.colorAt(x: Int(m.center * k), y: Int((m.top + m.side / 2) * k)) ?? .clear
        return (Int((c.redComponent * 255).rounded()), Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
    }

    @Test func theBrightnessSettingDimsTheAlbumScreen() throws {
        let lit = InnerHostSnapshotTests.wide()
        var dim = lit
        dim.brightness = 0  // the lowest step: 40 % (`screenDim`)
        #expect(dim.innerShows && dim.screenDim < 0.41)
        let a = try middle(lit, "lit", srgb: false), b = try middle(dim, "dim", srgb: false)
        // Black at 60 % over the screen: each channel near 40 % of the lit one.
        for (x, y) in [(a.r, b.r), (a.g, b.g), (a.b, b.b)] {
            #expect(abs(Double(y) - Double(x) * dim.screenDim) <= 2, "lit \(a), dim \(b)")
        }
    }

    @Test func keepScreenOnsDarkLookCoversTheAlbumScreen() throws {
        let lit = InnerHostSnapshotTests.wide()
        var dark = lit
        dark.keepScreenOn = true
        dark.backlightDark = true
        let a = try middle(lit, "lit"), b = try middle(dark, "dark")
        let want = (Int(LockDim.table[a.r]), Int(LockDim.table[a.g]), Int(LockDim.table[a.b]))
        #expect(abs(b.r - want.0) <= 10 && abs(b.g - want.1) <= 10 && abs(b.b - want.2) <= 10,
                "dark \(b), want \(want) (lit \(a))")
    }

    /// Codex on #1223: the dark copy draws the same background picture as the lit screen (the
    /// skin's `InnerBackdropCache`, shared), through the dark look's formula.
    @Test func theDarkCopyKeepsTheAlbumsBackground() throws {
        let cache = InnerBackdropCache()
        let red = try #require(PocketSnapshotTests.solidImage(red: 0.85, green: 0.35, blue: 0.2))
        cache.add(red, for: "applemusic:album:4", keeping: ["applemusic:album:4"])
        func corner(_ s: AppState, _ name: String) throws -> (r: Int, g: Int, b: Int) {
            let skin = PocketSkin(state: s, interactive: false, phone: true, innerCache: cache)
                .environment(\.artwork, InnerAlbumScreenSnapshotTests.art)
                .frame(width: InnerAlbumScreenSnapshotTests.duo.width, height: InnerAlbumScreenSnapshotTests.duo.height)
            let renderer = ImageRenderer(content: skin)
            renderer.scale = CGFloat(InnerAlbumScreenSnapshotTests.scale)
            let image = try #require(renderer.cgImage, "\(name): no picture")
            return shots.raw(NSBitmapImageRep(cgImage: image), 40, 40)
        }
        let lit = InnerHostSnapshotTests.wide()
        var dark = lit
        dark.keepScreenOn = true
        dark.backlightDark = true
        let a = try corner(lit, "lit"), b = try corner(dark, "dark")
        #expect(a.r > a.g + 20, "the lit screen does not show the album's red background: \(a)")
        let want = (Int(LockDim.table[a.r]), Int(LockDim.table[a.g]), Int(LockDim.table[a.b]))
        #expect(abs(b.r - want.0) <= 10 && abs(b.g - want.1) <= 10 && abs(b.b - want.2) <= 10,
                "dark corner \(b), want \(want) (lit \(a))")
    }

    /// Codex on #1223: the dark copy draws the open album's song rows (it has no scroll view)
    /// at the live list's scroll (`InnerBackdropCache.songTops`). Drawn as the copy draws it
    /// (`pocketSnapshot`), with no live list beside it, which would write its own place.
    @Test func theDarkCopyShowsTheSongRowsWhereTheyAre() throws {
        let s = InnerSleeveSnapshotTests.opened()
        let m = InnerMeasures.duo, k = InnerAlbumScreenSnapshotTests.scale
        func rows(_ top: CGFloat, _ name: String) throws -> [UInt8] {
            let cache = InnerBackdropCache()
            cache.songTops["applemusic:album:4"] = top
            let screen = InnerAlbumScreen(state: s, cache: cache)
                .environment(\.pocketSnapshot, true)
                .environment(\.innerBackdropCache, cache)
                .environment(\.artwork, InnerAlbumScreenSnapshotTests.art)
                .frame(width: InnerAlbumScreenSnapshotTests.duo.width, height: InnerAlbumScreenSnapshotTests.duo.height)
            let renderer = ImageRenderer(content: screen)
            renderer.scale = CGFloat(k)
            let image = try #require(renderer.cgImage, "\(name): no picture")
            let bitmap = NSBitmapImageRep(cgImage: image)
            if let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"],
               let png = bitmap.representation(using: .png, properties: [:]) {
                try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("phone-inner-\(name).png"))
            }
            // The rows area: right of the spine, under the page's header.
            var out: [UInt8] = []
            // Set #1243: the header's height comes from `InnerPageHeader` (#1227 removed `InnerSongPage.header`).
            let rowsTop: Double = m.pagesTop + Double(InnerPageHeader.of(m).height) + 4
            let rowsFoot: Double = m.pagesTop + m.pageSide - 40
            for y in stride(from: rowsTop, to: rowsFoot, by: 2) {
                for x in stride(from: m.spine + 20, to: m.spine + 300, by: 3) {
                    let c = shots.raw(bitmap, x, y)
                    out.append(UInt8(max(c.r, c.g, c.b)))
                }
            }
            return out
        }
        let atTop = try rows(0, "copy-rows-top"), down = try rows(88, "copy-rows-down")
        #expect((atTop.max() ?? 0) > 120, "no song rows in the copy: brightest \(atTop.max() ?? 0)")
        let changed = zip(atTop, down).filter { abs(Int($0) - Int($1)) > 20 }.count
        #expect(changed > 50, "the copy's rows do not follow the list's scroll (\(changed) points changed)")
    }
}
