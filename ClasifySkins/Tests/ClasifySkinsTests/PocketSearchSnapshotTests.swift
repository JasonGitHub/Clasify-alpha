import ClasifyCore
import Testing

@testable import ClasifySkins

/// CLA-183, card CS: snapshots of the Search screen. Points: the field from y 57 to 79, the 34
/// point result rows from y 83, and the letter strip's blue box from x 169 to 197 and y 227 to
/// 252, with a white A in its middle.
extension PocketSnapshotTests {
    static func searchRowCenter(_ index: Int) -> Int { 83 + 17 + 34 * index }

    /// Search over the main menu, with `query` typed and its results.
    func onSearch(_ query: String) -> AppState {
        var s = sampleState()
        s.searchOn = true
        s.artists = [Playlist(id: "spotify:artist:low", name: "The Lowlights", tracks: []),
                     Playlist(id: "spotify:artist:orbit", name: "Low Orbit", tracks: [])]
        s.library[1].tracks[0] = Track(id: "spotify:track:glow", title: "Sodium Glow", artist: "Hana & the Static", duration: 200)
        s.loadedTracks = [Playlist.likedSongsID, "spotify:playlist:a"]
        s.stack = [Frame(screen: .main), Frame(screen: .search)]
        s.searchQuery = query
        s.searchIndex = Search.Index(s)
        s.searchResults = s.searchIndex?.results(query) ?? []
        return s
    }






    /// The field and the strip stay in place: the field's border at y 57 and 78, the strip's box
    /// at y 239. Five 34 point rows once pushed them out of the screen (Jason, build 458).
    func expectFieldAndStripInPlace(_ shot: Snapshot, _ name: String) {
        let x = Self.screenLeft + 200
        #expect((55...59).contains { !shot.isLight(x, $0) }, "\(name): the field's top border")
        #expect(shot.isLight(x, 68), "\(name): the white field")
        #expect((76...80).contains { !shot.isLight(x, $0) }, "\(name): the field's bottom border")
        #expect(shot.isBlue(Self.screenLeft + 140, 239), "\(name): the strip's box")
    }

}
