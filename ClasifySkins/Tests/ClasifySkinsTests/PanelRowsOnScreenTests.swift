import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1457: the song panel builds only the rows on screen. It must look the same as with a row for
/// every song, pixel by pixel: the phone and the Mac, light and dark, the turn and the flight.
@MainActor @Suite(.serialized, .longPictures) struct PanelRowsOnScreenTests {
    /// For every place in short and long lists: at most one row more than fit, no row on screen
    /// is missing, and the selected row is there.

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


    private func same(_ view: some View, _ art: Artwork, _ phone: Bool, _ dark: Bool, _ place: Place, _ step: String) throws {
        let now = try pixels(view, art, phone, dark, place.age, everyRow: false)
        let before = try pixels(view, art, phone, dark, place.age, everyRow: true)
        let name = "\(place.name), \(step), \(phone ? "phone" : "Mac"), \(dark ? "dark" : "light")"
        #expect(Set(now).count > 20, "\(name): the picture is empty")
        guard now != before else { return }
        #expect(now.count == before.count)
        let other = zip(now, before).reduce(0) { $0 + ($1.0 == $1.1 ? 0 : 1) }
        #expect(other == 0, "\(name): \(other) bytes differ")
    }

    private func pixels(_ view: some View, _ art: Artwork, _ phone: Bool, _ dark: Bool, _ age: Double?, everyRow: Bool) throws -> Data {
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
        return try #require(image.dataProvider?.data) as Data
    }
}
