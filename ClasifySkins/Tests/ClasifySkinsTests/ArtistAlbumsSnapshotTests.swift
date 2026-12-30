import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// CLA-406: an artist's albums on the iPhone, with "All" on top (Designer 3's
/// artist-albums-spec.md). Nothing new is drawn: the list is the Artists list with other names,
/// so each picture is compared with an Artists screen that has those names. Made-up names and
/// drawn covers only. Pictures for the MATCH at 3x:
/// `artist-albums-<phone>-<state>-<white or dark>.png`.
@Suite(.serialized, .longPictures) @MainActor struct ArtistAlbumsSnapshotTests {
    typealias Phone = PocketSnapshotTests.Phone
    static let artist = "applemusic:artist:70"
    static let few = ["Amber Rooms", "Harbor Lights", "Night Ferry", "Slow Weather"]
    static let long = ["Amber Rooms", "Harbor Lights and Other Songs for the Long Way Home", "Night Ferry", "Slow Weather"]
    static let many = few + ["Blue Lanterns", "Copper Sky", "Driftwood", "Evening Post", "Glass Orchard", "Kites", "Marble Hours", "Paper Boats"]

    /// The phone with one artist's `albums`, two songs in each. The other artists have one album.
    func library(_ albums: [String], name: String = "The Paper Tides") -> AppState {
        var s = PocketSnapshotTests().phoneLibrary()
        s.setupDone = true
        let songs = albums.enumerated().flatMap { i, album in
            (1...2).map { n in
                Track(id: "p\(i)-\(n)", title: "Tide \(i + 1).\(n)", artist: name, duration: 200, coverID: "p\(i)",
                      album: Album(id: "applemusic:album:p\(i)", name: album, artist: name))
            }
        }
        for i in s.library.indices where s.library[i].id == Playlist.libraryID { s.library[i].tracks += songs }
        s.artists = [("applemusic:artist:69", "Artist 1"), (Self.artist, name), ("applemusic:artist:71", "Velvet Compass")]
            .map { Playlist(id: $0.0, name: $0.1, tracks: []) }
        s.artistsLoaded = true
        s.library.append(Playlist(id: Self.artist, name: "", tracks: songs))
        s.loadedTracks.insert(Self.artist)
        return s
    }

    /// Artists with the artist selected and its covers on the right: the screen before the press.
    func artists(_ s: AppState) -> AppState {
        var s = s
        s.stack = [Frame(screen: .main), Frame(screen: .artists)]
        s.top.sel = 1
        s.artRow = .artist(Self.artist)
        s.refreshArt()
        return s
    }

    /// The artist's albums with row `sel` selected. On "All" the covers of the artist's row stay.
    func albums(_ s: AppState, sel: Int = 0) -> AppState {
        var s = artists(s)
        s.stack.append(Frame(screen: .artistAlbums(artist: Self.artist)))
        s.top.sel = sel
        s.top.off = max(0, sel - s.shownRows + 1)
        let rows = s.rows(for: s.top)
        if case .album(let id) = rows[sel] { s.artRow = .album(id); s.refreshArt() }
        return s
    }

    /// An Artists screen whose rows have the names of `s`'s rows, with the same selection and covers.
    func twin(_ s: AppState) -> AppState {
        var t = s
        t.artists = s.rows(for: s.top).enumerated().map { i, row in
            Playlist(id: "applemusic:artist:9\(i)", name: Labels.row(row, on: s.top.screen, in: s).label, tracks: [])
        }
        var frame = Frame(screen: .artists)
        frame.sel = s.top.sel; frame.off = s.top.off
        t.stack = [Frame(screen: .main), frame]
        return t
    }

    /// The states of the MATCH list. "one-album" is "All" and that album (#1467).
    func states() -> [(name: String, state: AppState)] {
        let one = library(["Amber Rooms"])
        return [
            ("artists-before", artists(library(Self.few))), ("all", albums(library(Self.few))),
            ("album", albums(library(Self.few), sel: 2)), ("long-name", albums(library(Self.long), sel: 2)),
            ("long-name-not-selected", albums(library(Self.long))),
            ("more-than-rows", albums(library(Self.many))), ("more-than-rows-end", albums(library(Self.many), sel: 12)),
            ("one-album", albums(one)), ("one-album-selected", albums(one, sel: 1)),
        ]
    }

    /// A drawn cover for each ID: a colored ground with a lighter disc, its color from the ID.
    func covers() throws -> Artwork {
        var made: [String: CGImage] = [:]
        for (i, id) in (0..<12).map({ "p\($0)" }).enumerated() {
            let hue = Double(i) / 12
            let drawn = ZStack {
                Color(hue: hue, saturation: 0.6, brightness: 0.55)
                Circle().fill(Color(hue: hue, saturation: 0.35, brightness: 0.9)).frame(width: 220, height: 220).offset(x: 40, y: 30)
            }.frame(width: 600, height: 600).clipped()
            let image: CGImage = try #require(ImageRenderer(content: drawn).cgImage)
            made[id] = image
        }
        let fixed = made
        return Artwork { fixed[$0] }
    }

    func shot(_ s: AppState, _ phone: Phone, _ look: ColorScheme, _ art: Artwork) throws -> CGImage {
        let renderer = ImageRenderer(content: PocketSkin(state: s, interactive: false, phone: true)
            .environment(\.colorScheme, look).environment(\.phoneSafeArea, phone.safe)
            .environment(\.artwork, art).environment(\.animationTime, 1)
            .frame(width: phone.size.width, height: phone.size.height))
        renderer.scale = 3
        return try #require(renderer.cgImage)
    }

    /// The pixels of a box of the phone's screen, in the screen's units.
    func part(_ image: CGImage, _ phone: Phone, _ box: CGRect) throws -> [UInt8] {
        let look = PhoneLook(size: phone.size, safe: phone.safe, screenHeight: PocketMeasures.phone.screenHeight)
        let k = look.scale * 3
        let px = CGRect(x: look.screen.minX * 3 + box.minX * k, y: look.screen.minY * 3 + box.minY * k,
                        width: box.width * k, height: box.height * k).integral
        let cut = try #require(image.cropping(to: px))
        return try #require(K3DRimTests.rgba(cut, cut.width, cut.height))
    }

    /// The list and the covers: all under the title bar's line, inside the round corners' rows.
    static let underTitle = CGRect(x: 0, y: 20, width: 300, height: PocketMeasures.phone.screenHeight - 21)
    /// The covers beside the pane, and the end of the title bar with the play mark.
    static let covers = CGRect(x: 152, y: 2, width: 146, height: PocketMeasures.phone.screenHeight - 4)
    static let playMark = CGRect(x: 130, y: 1, width: 18, height: 17)

    /// Each state on both phones in White and Dark: the picture for the MATCH, and the list equal
    /// to the Artists list with the same names.

    /// The press on an artist: the covers beside the pane do not change ("All" is selected).

    /// The title is the artist's name. A long one fades before the play mark, as the other titles.

    /// The rows: "All" first, then one line for each album; on Albums the same album has two.

    /// The switch changes no other screen: Artists, Albums and the song lists are today's pixels.
}
