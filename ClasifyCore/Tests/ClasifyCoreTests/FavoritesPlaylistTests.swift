import ClasifyCore
import Testing

/// CLA-200 step 1: pins today's match, so the change to other languages shows in a test.
@Suite struct FavoritesPlaylistTests {
    @Test func theEnglishNameMatches() {
        #expect(FavoritesPlaylist.matches(name: "Favorite Songs"))
    }

    /// Today a translated name is not found (CLA-200), and not the UK English one either (names
    /// from Apple's support page 111118). This test changes when Jason picks a way.
    @Test(arguments: ["Favourite Songs", "お気に入りの曲", "Lieblingstitel", "Morceaux favoris", "favorite songs", "Favorite Songs ", ""])
    func anotherNameDoesNotMatchToday(_ name: String) {
        #expect(!FavoritesPlaylist.matches(name: name))
    }

    @Test func aUserPlaylistDoesNotMatch() {
        #expect(!FavoritesPlaylist.matches(name: "Road Trip"))
    }
}
