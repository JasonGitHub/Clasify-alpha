import ClasifyCore
import Testing

/// CLA-200: the favorites list is found by Apple's own name in 12 languages (Jason OK 08:12 JST
/// 12-24). The three uses in ClasifyAppleMusic (find it, hide it from Playlists, keep it out of
/// the merged All list) call `find` and `withoutFavorites`, tested here with a stand-in list.
@Suite struct FavoritesPlaylistTests {
    /// A library playlist as the reads see it: an ID and a name.
    struct List: Equatable {
        let id: String
        let name: String
    }

    /// The 12 names written out again, so a change to the list in the code shows here.
    static let apple = [
        "Favorite Songs", "Favourite Songs", "お気に入りの曲", "Lieblingstitel", "Morceaux favoris",
        "Canciones Favoritas", "Brani preferiti", "Músicas Favoritas", "Favoriete nummers",
        "喜爱的歌曲", "喜好歌曲", "즐겨찾는 노래",
    ]

    @Test func theListHoldsTheTwelveNamesOnceEach() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theListHoldsTheTwelveNamesOnceEach") }

        #expect(FavoritesPlaylist.names == Self.apple)
        #expect(Set(FavoritesPlaylist.names).count == 12)
    }

    @Test(arguments: apple) func everyNameMatches(_ name: String) {
        #expect(FavoritesPlaylist.matches(name: name))
    }

    @Test func theEnglishNameIsUnchanged() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theEnglishNameIsUnchanged") }

        #expect(FavoritesPlaylist.englishName == "Favorite Songs")
        #expect(FavoritesPlaylist.matches(name: "Favorite Songs"))
        #expect(FavoritesPlaylist.names.first == "Favorite Songs")
    }

    /// Exact match only: other case, spaces, a prefix or a longer name is a person's own list.
    @Test(arguments: apple) func onlyTheExactNameMatches(_ name: String) {
        for near in [name.lowercased(), name.uppercased(), " " + name, name + " ", name + "\n",
                     name + " 2", "My " + name, String(name.dropLast()), name + name]
        where near != name {
            #expect(!FavoritesPlaylist.matches(name: near), "\(near)")
        }
    }

    @Test(arguments: ["", "Road Trip", "Favorites", "Favorite", "Songs", "Liked Songs", "お気に入り", "Favorite  Songs"])
    func otherNamesDoNotMatch(_ name: String) {
        #expect(!FavoritesPlaylist.matches(name: name))
    }

    /// Swift compares Unicode text by its look: an accent written as two code points is the
    /// same name (a name from another source may come in that form).
    @Test func anAccentInTwoCodePointsStillMatches() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAccentInTwoCodePointsStillMatches") }

        #expect(FavoritesPlaylist.matches(name: "Mu\u{301}sicas Favoritas"))
    }

    // MARK: Use 1: find the list (`AppleMusicReads.playlist` for Favorite Songs)

    @Test(arguments: apple) func eachNameIsFoundAmongOtherLists(_ name: String) {
        let lists = [List(id: "a", name: "Road Trip"), List(id: "f", name: name), List(id: "b", name: "Gym")]
        #expect(FavoritesPlaylist.find(lists, name: \.name) == List(id: "f", name: name))
    }

    @Test func noMatchFindsNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noMatchFindsNothing") }

        #expect(FavoritesPlaylist.find([List(id: "a", name: "Road Trip"), List(id: "b", name: "favorite songs")], name: \.name) == nil)
        #expect(FavoritesPlaylist.find([List](), name: \.name) == nil)
    }

    /// Two lists that both match: the first in MusicKit's order wins, whatever the language.
    @Test func whenTwoMatchTheFirstWins() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) whenTwoMatchTheFirstWins") }

        let english = List(id: "e", name: "Favorite Songs")
        let japanese = List(id: "j", name: "お気に入りの曲")
        #expect(FavoritesPlaylist.find([english, japanese], name: \.name) == english)
        #expect(FavoritesPlaylist.find([japanese, english], name: \.name) == japanese)
        let again = List(id: "e2", name: "Favorite Songs")
        #expect(FavoritesPlaylist.find([english, again], name: \.name) == english)
    }

    // MARK: Uses 2 and 3: hidden from Playlists, kept out of the merged All list

    @Test(arguments: apple) func eachNameIsLeftOutAndTheOthersKeepTheirOrder(_ name: String) {
        let lists = [List(id: "a", name: "Road Trip"), List(id: "f", name: name), List(id: "b", name: "Gym")]
        #expect(FavoritesPlaylist.withoutFavorites(lists, name: \.name).map(\.id) == ["a", "b"])
    }

    @Test func aNearNameStaysAsANormalPlaylist() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aNearNameStaysAsANormalPlaylist") }

        let lists = [List(id: "a", name: "My Favorite Songs"), List(id: "b", name: "favourite songs"), List(id: "c", name: "Lieblingstitel 2025")]
        #expect(FavoritesPlaylist.withoutFavorites(lists, name: \.name) == lists)
    }

    /// Two lists that both match are both left out, as the English name did before.
    @Test func whenTwoMatchBothAreLeftOut() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) whenTwoMatchBothAreLeftOut") }

        let lists = [List(id: "e", name: "Favorite Songs"), List(id: "a", name: "Gym"), List(id: "j", name: "お気に入りの曲")]
        #expect(FavoritesPlaylist.withoutFavorites(lists, name: \.name).map(\.id) == ["a"])
    }

    /// Known trade-off: a person's own list named exactly like another language's favorites
    /// list (for example "Lieblingstitel" on an English phone) is left out of Playlists and All.
    @Test func aPersonsListWithAnotherLanguagesExactNameIsLeftOut() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPersonsListWithAnotherLanguagesExactNameIsLeftOut") }

        let lists = [List(id: "e", name: "Favorite Songs"), List(id: "mine", name: "Lieblingstitel")]
        #expect(FavoritesPlaylist.withoutFavorites(lists, name: \.name).isEmpty)
        #expect(FavoritesPlaylist.find(lists, name: \.name)?.id == "e")
    }

    @Test func noListsGiveNoLists() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noListsGiveNoLists") }

        #expect(FavoritesPlaylist.withoutFavorites([List](), name: \.name).isEmpty)
    }
}
