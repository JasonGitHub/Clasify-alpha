import Testing

@testable import ClasifyCore

/// CLA-320 (build 101): the library add finds a song played from an outside album in the
/// catalog songs that album's read already gave, with no catalog check.
@Suite struct KnownCatalogSongsTests {
    struct Song: Equatable { let id: String; let title: String }

    private func known(_ songs: [Song]) -> KnownCatalogSongs<Song> {
        var known = KnownCatalogSongs<Song>()
        known.keep(songs, id: \.id)
        return known
    }

    @Test func findsAKeptSongByItsCatalogID() {
        let songs = [Song(id: "1802628526", title: "a"), Song(id: "1802628527", title: "b")]
        #expect(known(songs).song("1802628527") == songs[1])
    }

    @Test func onlyTheSameIDMatches() {
        let found = known([Song(id: "1802628526", title: "a")])
        #expect(found.song("180262852") == nil)
        #expect(found.song("18026285260") == nil)
        #expect(found.song("i.1802628526") == nil)
    }

    @Test func nothingKeptFindsNothing() {
        #expect(KnownCatalogSongs<Song>().song("1802628526") == nil)
    }

    @Test func aSecondAlbumAddsToTheFirst() {
        var found = known([Song(id: "1", title: "a")])
        found.keep([Song(id: "2", title: "b")], id: \.id)
        #expect(found.song("1")?.title == "a" && found.song("2")?.title == "b")
    }

    @Test func logOutForgetsAll() {
        var found = known([Song(id: "1", title: "a")])
        found.forgetAll()
        #expect(found.song("1") == nil)
    }
}
