import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1457: the song panel builds only the rows on screen. It must look the same as with a row for
/// every song, pixel by pixel: the phone and the Mac, light and dark, the turn and the flight.
@MainActor @Suite(.serialized) struct PanelRowsOnScreenTests {
    /// For every place in short and long lists: at most one row more than fit, no row on screen
    /// is missing, and the selected row is there.
    @Test func atMostOneRowMoreThanFits() {
        for m in [PocketMeasures(), .phone] {
            for songs in [0, 1, 5, 6, 9, 10, 11, 25, 100] {
                let height = AlbumPanel.height(songs: songs, m: m), room = AlbumPanel.rowsHeight(height, m: m)
                for sel in 0..<max(songs, 1) {
                    for off in max(0, sel - panelRows + 1)...sel {
                        let rows = AlbumPanel.rowsOnScreen(off: off, songs: songs, height: height, m: m)
                        #expect(rows.count <= AlbumPanel.shapeRows(height, m: m) + 1)
                        guard songs > 0 else { #expect(rows.isEmpty); continue }
                        let scroll = AlbumPanel.scroll(off: off, songs: songs, height: height, m: m)
                        for i in 0..<songs {
                            let top = CGFloat(i) * m.panelRow - scroll
                            let shows = top + m.panelRow > 0.001 && top < room - 0.001
                            #expect(!shows || rows.contains(i), "\(songs) songs, off \(off): row \(i) is missing")
                        }
                        #expect(rows.contains(sel), "\(songs) songs, off \(off): the selected row \(sel) is missing")
                    }
                }
            }
        }
    }

    struct Place: Sendable {
        let name: String, songs: Int, sel: Int, off: Int
        /// Seconds after the load ended, while the rows arrive.
        var age: Double? = nil
        var loading = false
    }

    nonisolated static let places = [
        Place(name: "short", songs: 3, sel: 1, off: 0),
        Place(name: "top", songs: 100, sel: 0, off: 0),
        Place(name: "middle", songs: 100, sel: 52, off: 47),
        Place(name: "end", songs: 100, sel: 99, off: 94),
        Place(name: "loading", songs: 100, sel: 0, off: 0, loading: true),
        Place(name: "arriving", songs: 100, sel: 0, off: 0, age: 0.15),
        Place(name: "arriving-middle", songs: 100, sel: 52, off: 47, age: 0.15),
    ]

    @Test(arguments: places) func thePanelLooksTheSame(_ place: Place) throws {
        for phone in [true, false] {
            for dark in phone ? [false, true] : [false] {
                var (state, art) = PocketSnapshotTests().panelState(
                    .init(name: place.name, dark: dark, songs: place.songs, scrolled: false, sel: place.sel, off: place.off), phone: phone)
                // Long titles: the selected one scrolls and the others fade out.
                for l in state.library.indices {
                    for t in state.library[l].tracks.indices where t % 2 == 0 {
                        state.library[l].tracks[t].title += " with a long title that does not fit on one row"
                    }
                }
                state.scrollUntil = 1e12  // the scroll bar shows
                state.top.loading = place.loading
                let panel = try #require(AlbumPanel.Shown(state))
                for part in [0.55, 0.75, 1] {
                    try same(AlbumPanelCard(turn: part, panel: panel, state: state), art, phone, dark, place, "turn \(part)")
                }
                for part in [0, 0.25, 0.45] {
                    try same(CoverFly(fly: part, panel: panel, state: state), art, phone, dark, place, "flight \(part)")
                }
            }
        }
    }

    private func same(_ view: some View, _ art: Artwork, _ phone: Bool, _ dark: Bool, _ place: Place, _ step: String) throws {
        let now = try pixels(view, art, phone, dark, place.age, everyRow: false)
        let before = try pixels(view, art, phone, dark, place.age, everyRow: true)
        let name = "\(place.name), \(step), \(phone ? "phone" : "Mac"), \(dark ? "dark" : "light")"
        #expect(Set(now).count > 20, "\(name): the picture is empty")
        #expect(now.count == before.count)
        let other = zip(now, before).reduce(0) { $0 + ($1.0 == $1.1 ? 0 : 1) }
        #expect(other == 0, "\(name): \(other) bytes differ")
    }

    private func pixels(_ view: some View, _ art: Artwork, _ phone: Bool, _ dark: Bool, _ age: Double?, everyRow: Bool) throws -> [UInt8] {
        let m = phone ? PanelBuildTimeTests.measures : PocketMeasures()
        let palette: PocketPalette = !phone ? .mac : dark ? .dark : .white
        let renderer = ImageRenderer(content: view
            .environment(\.pocketMeasures, m).environment(\.pocketPalette, palette)
            .environment(\.artwork, art)
            .environment(\.animationTime, 6)  // the long title is on its way
            .environment(\.loadEndAge, age)
            .environment(\.panelBuildsEveryRow, everyRow)
            .frame(width: 300, height: 285, alignment: .topLeading))
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        return [UInt8](try #require(image.dataProvider?.data) as Data)
    }
}
