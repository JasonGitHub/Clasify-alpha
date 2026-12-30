import AppKit
import ClasifyCore
import SwiftUI
import Testing

@testable import ClasifySkins

/// #1259 (Jason's BUILD OK 15:57 JST 12-24, spec design-review/iphone-cx/sideways/album-opens/
/// spec.md): an album that opens before its whole song list was read shows the songs wait, also
/// when some of its songs are in the library; when the read ends, the rows arrive top to bottom
/// (`LoadArrival`) and the count shows once. Pictures for the MATCH, on a 17 Pro Max on its side
/// and on the Duo's inner screen: `duo-inner-album-opens-<side|duo>-<what>.png`.
@Suite @MainActor struct InnerAlbumOpensTests {
    let shots = InnerAlbumScreenSnapshotTests()
    static let id = "applemusic:album:4"

    /// Album 4 with 2 songs in the library, opened in the middle at 103 before its songs were
    /// read (`offline`: with Offline Mode on); and its whole list of 12 songs.
    static func opened(offline: Bool = false) -> (s: AppState, whole: [Track]) {
        var s = InnerAlbumScreenSnapshotTests.albums()
        let album = Album(id: id, name: "Album 4", artist: "Artist 4")
        let whole = (0..<12).map { i in
            Track(id: i == 0 ? "t4" : "t4.\(i)", title: "Song \(i + 1)", artist: "a", duration: Double(150 + 13 * i), coverID: "c4", album: album)
        }
        s.library[0].tracks = s.library[0].tracks.map { $0.id == "t4" ? whole[0] : $0 } + [whole[1]]
        if offline { s.offlineSetting = true }  // Offline Mode on, as `InnerStatesTests.offline()`
        _ = reduce(&s, .screenShape(.wide), InnerSleeveSnapshotTests.at(100))
        _ = reduce(&s, .flowTap(index: 4), InnerSleeveSnapshotTests.at(100))
        _ = reduce(&s, .flowTap(index: 4), InnerSleeveSnapshotTests.at(103))
        #expect(s.innerAlbum?.id == id && s.inner.open && s.tracks(in: id).count == 2)
        return (s, whole)
    }

    func answered(_ s: AppState, _ tracks: [Track]?) -> AppState {
        var s = s
        _ = reduce(&s, .tracksLoaded(token: s.inner.songs?.token ?? -1, playlist: Self.id, tracks: tracks), InnerSleeveSnapshotTests.at(103.8))
        return s
    }

    func shot(_ s: AppState, _ side: Bool, loadAge: Double? = nil, fold: Double = 1, _ what: String) throws -> NSBitmapImageRep {
        try shots.render(s, place: 4, size: side ? InnerAlbumScreenSnapshotTests.side : InnerAlbumScreenSnapshotTests.duo,
                         fold: fold, loadAge: loadAge, "album-opens-\(side ? "side" : "duo")-\(what)")
    }

    /// The brightest white in the rows' title column of the song page, rows 1 to 4.
    func titles(_ b: NSBitmapImageRep, _ side: Bool) -> Int {
        let m = side ? InnerMeasures.side : InnerMeasures.duo, h: Double = side ? 66 : 92
        var most = 0
        for y in stride(from: m.pagesTop + h + 14, to: m.pagesTop + h + 4 * 44, by: 0.5) {
            for x in stride(from: m.spine + 60, to: m.spine + 180, by: 0.5) {
                let c = shots.rgb(b, x, y)
                most = max(most, min(c.r, c.g, c.b))
            }
        }
        return most
    }




}
