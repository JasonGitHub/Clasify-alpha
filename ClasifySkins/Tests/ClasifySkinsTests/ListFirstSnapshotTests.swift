import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1425 (`Features.listFirst`): a large library's first load. Its names show at
/// once, a cover on its way is the blue-grey square with the note, and no name moves when the
/// covers come. 1,000 made-up albums of 10 songs, drawn covers. Pictures for Designer 2's MATCH
/// with the mock: `list-first-<phone>-<albums or flow>-<names, part or done>-<white or dark>.png`.
@Suite(.serialized, .longPictures) @MainActor struct ListFirstSnapshotTests {
    typealias Load = (name: String, covers: (Int) -> Bool)
    static let env = Dependencies(now: { 100 }, random: { _ in 0 })
    static let list = Playlist.libraryID

    /// Album `i`'s name. Names sort as their numbers do.
    static func album(_ i: Int) -> String {
        let first = ["Amber", "Autumn", "Blue", "Bright", "Calm", "City", "Copper", "Dawn", "Distant", "Early",
                     "Evening", "Faded", "First", "Golden", "Green", "Harbor", "Hidden", "Island", "Late", "Little",
                     "Lost", "Low", "Marble", "Midnight", "Morning", "Night", "Northern", "Open", "Paper", "Quiet",
                     "River", "Second", "Silver", "Slow", "Small", "Summer", "Velvet", "Warm", "Winter", "Yellow"]
        let second = ["Air", "Avenue", "Bay", "Bridges", "Clouds", "Days", "Echoes", "Fields", "Gardens", "Hills",
                      "Hours", "Lanterns", "Letters", "Lights", "Maps", "Orchard", "Postcards", "Rain", "Roads", "Rooms",
                      "Signals", "Stories", "Streets", "Waves", "Windows"]
        return first[i / 25] + " " + second[i % 25]
    }

    /// The library's songs as their first read gives them: names, no covers.
    static let songs: [ClasifyCore.Track] = (0..<10_000).map { n in
        let i = n / 10
        return ClasifyCore.Track(id: "s\(n)", title: "Song \(n % 10 + 1)", artist: "Artist \(i % 70)", duration: 200,
                                 album: Album(id: "applemusic:album:lf\(i)", name: album(i), artist: "Artist \(i % 70)"),
                                 number: n % 10 + 1, coverUnknown: true)
    }

    /// The names are in, then the covers of the albums that `covers` takes land.
    func state(_ screen: Screen, sel: Int, covers: (Int) -> Bool) throws -> AppState {
        var s = PocketSnapshotTests().phoneLibrary()
        s.setupDone = true
        s.library.removeAll { $0.id == Self.list || $0.id.hasPrefix("spotify:playlist:") }
        s.loadedTracks.remove(Self.list)
        s.stack = [Frame(screen: .main), Frame(screen: screen, loading: true, token: 77)]
        reduce(&s, .coversFound(CoverLanding(list: Self.list, step: .started)), Self.env)
        reduce(&s, .tracksLoaded(token: 77, playlist: Self.list, tracks: Self.songs), Self.env)
        try #require(s.albums.count == 1_000 && !s.top.loading)
        s.top.sel = sel
        s.top.off = max(0, sel - 2)
        if screen == .albums { s.artRow = .album(s.albums[sel].id); s.refreshArt() }
        var landed: [String: CatalogCover] = [:]
        for (n, song) in Self.songs.enumerated() where covers(n / 10) { landed[song.id] = CatalogCover(small: "c\(n / 10)", large: "c\(n / 10)L") }
        if !landed.isEmpty { reduce(&s, .coversFound(CoverLanding(list: Self.list, step: .found, covers: landed)), Self.env) }
        return s
    }

    /// Ten drawn covers, one for each album by its number, far apart in color for neighbors.
    func artwork() throws -> Artwork {
        let made = try (0..<10).map { i -> CGImage in
            let hue = Double(i * 3 % 10) / 10
            let drawn = ZStack {
                Color(hue: hue, saturation: 0.6, brightness: 0.55)
                Circle().fill(Color(hue: hue, saturation: 0.35, brightness: 0.9)).frame(width: 220, height: 220).offset(x: 40, y: 30)
            }.frame(width: 600, height: 600).clipped()
            return try #require(ImageRenderer(content: drawn).cgImage)
        }
        return Artwork { id in Int(id.dropFirst().prefix { $0.isNumber }).map { made[$0 % 10] } }
    }

    /// `selected`: the album in the right half or in the middle.
    func loads(_ selected: Int) -> [Load] {
        [("names", { _ in false }), ("part", { $0 != selected && $0 % 5 < 3 }), ("done", { _ in true })]
    }


    /// The iPhone Duo's front display (4:3, two-line rows) shows the same steps:
    /// `duo-outer-list-first-<albums or flow>-<names, part or done>.png`.

    /// Part 3: Songs "All" (the library and 500 playlist songs) and a playlist of 200 songs. They draw
    /// titles only, so the whole screen stays as it was when the names came:
    /// `list-first-<phone>-<songs or playlist>-<names, part or done>-<white or dark>.png`.

    static func save(_ image: CGImage, _ name: String) throws {
        guard let dir = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] else { return }
        let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
        try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }

    /// At rest the fade's own layers draw nothing new: the square and a cover are as built.
}

/// The fade itself, in a real window (`BrightnessFadeTests` says why).
@MainActor @Suite(.serialized, .windowTurn) struct ListFirstFadeTests {
    final class Model: ObservableObject { @Published var image: CGImage? }

    struct Scene: View {
        @ObservedObject var model: Model
        var body: some View {
            let art = CoverArt(image: model.image, notesSize: 51, softLayer: true, fadesIn: true)
            VStack(spacing: 0) {
                art.frame(width: 160, height: 160).clipped()
                art.reflection(side: 160, height: 58)
            }
            .background(Color.white)
        }
    }

    /// The cover comes over the whole square: no read is lighter than the square, as one with the
    /// white ground showing through would be. Part way it is between the two.

    /// The half screen's panel on the phone, with one album's cover as Albums gives it.
    final class Row: ObservableObject { @Published var tracks: [ClasifyCore.Track] = [] }

    struct Half: View {
        @ObservedObject var row: Row
        let art: Artwork
        var listFirst = true
        var body: some View {
            MainArtPanel(tracks: row.tracks, listFirst: listFirst)
                .frame(width: 150, height: 225)
                .environment(\.pocketMeasures, .phone).environment(\.artwork, art)
        }
    }

    static func album(_ cover: String?) -> [ClasifyCore.Track] {
        [ClasifyCore.Track(id: "s", title: "Song", artist: "Artist", duration: 200, coverID: cover,
                           largeCoverID: cover.map { $0 + "L" }, coverUnknown: cover == nil)]
    }

    /// The half screen, at its own 0.6 s: the square, then the album's cover fades in over it. A turn
    /// to an album whose cover is on its way ends on the square, with nothing of the last cover.
    /// Back again, the cover shows. No read is darker than the square: the ink behind never shows.

    /// Red and green low at the left of the panel, under the gloss and beside the note.
    static func color(_ image: CGImage) -> (red: Int, green: Int) {
        guard let p = K3DRimTests.rgba(image, image.width, image.height) else { return (-1, -1) }
        let at = (image.height * 4 / 5 * image.width + image.width / 10) * 4
        return (Int(p[at]), Int(p[at + 1]))
    }

    /// From a red cover to a green one, red and green together stay 255 through the fade: the ink
    /// behind never shows. The Mac's panel (`listFirst` off) is only printed, not judged.
}
