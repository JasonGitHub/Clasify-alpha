import Testing
@testable import ClasifyCore

/// CLA-202 (Jason 17:40 JST 12-12): the iPhone remembers the main menu covers, so the first
/// main menu draws them from the disk cache before the library read ends.
@MainActor
struct RememberedCoversTests {
    static func cover(_ i: Int) -> String { "https://is1-ssl.mzstatic.com/image/thumb/Music/\(i)/300x300bb.jpg" }
    static func large(_ i: Int) -> String { "https://is1-ssl.mzstatic.com/image/thumb/Music/\(i)/640x640bb.jpg" }
    static func remembered(_ ids: [Int]) -> [RememberedCover] { ids.map { RememberedCover(coverID: cover($0), largeCoverID: large($0)) } }
    /// Liked Songs with one song on each of `ids`' albums, with Apple covers.
    static func liked(_ ids: [Int]) -> Playlist {
        Playlist(id: Playlist.likedSongsID, name: "Liked Songs", tracks: ids.map {
            Track(id: "l\($0)", title: "Song \($0)", artist: "x", duration: 30, coverID: cover($0), largeCoverID: large($0))
        })
    }

    @Test func rememberedCoversShowBeforeTheLibraryRead() {
        var s = mainMenu()
        #expect(s.mainArt.isEmpty)
        send(&s, .coversRemembered(Self.remembered([1, 2, 3])))
        #expect(s.mainArt.map(\.coverID) == [1, 2, 3].map(Self.cover))
        #expect(s.mainArt.map(\.largeCoverID) == [1, 2, 3].map(Self.large))
        #expect(s.mainArt.allSatisfy { $0.title.isEmpty })  // the covers only, no song
        s.refreshArt()  // still no library: they stay
        #expect(s.mainArt.map(\.coverID) == [1, 2, 3].map(Self.cover))
        #expect(s.current == nil)  // no playing song comes back
    }

    @Test func onlyAppleCoversAndAtMost8AreKept() {
        var s = mainMenu()
        let spotify = RememberedCover(coverID: String(repeating: "ab", count: 20))
        let badLarge = RememberedCover(coverID: Self.cover(9), largeCoverID: "https://example.com/a.jpg")
        send(&s, .coversRemembered([spotify, badLarge] + Self.remembered(Array(0..<12))))
        #expect(s.rememberedArt == Self.remembered(Array(0..<mainArtCount)))
    }

    @Test func theRealCoversTakeOverWhenTheyAreKnown() {
        var s = mainMenu()
        send(&s, .coversRemembered(Self.remembered([1, 2, 3])))
        s.library = [Self.liked([4, 5])]
        s.refreshArt()
        #expect(Set(s.mainArt.compactMap(\.coverID)) == Set([4, 5].map(Self.cover)))
        #expect(s.rememberedArt.isEmpty)
    }

    @Test func theSameCoversKeepTheRememberedOrder() {
        var s = mainMenu()
        let order = [3, 1, 2]
        send(&s, .coversRemembered(Self.remembered(order)))
        s.library = [Self.liked([1, 2, 3])]
        for seed in [1, 7, 12345] {  // whatever order the seed picks
            var t = s
            t.artSeed = seed
            t.refreshArt()
            #expect(t.mainArt.map(\.coverID) == order.map(Self.cover))  // the panel does not fade
            #expect(t.mainArt.map(\.id) == order.map { "l\($0)" })  // the real songs now
        }
    }

    @Test func coversToRememberAreTheShownAppleCoversWhileSignedIn() {
        var s = mainMenu()
        s.mainArt = [
            Track(id: "a", title: "A", artist: "x", duration: 1, coverID: Self.cover(1), largeCoverID: Self.large(1)),
            Track(id: "b", title: "B", artist: "x", duration: 1, coverID: String(repeating: "cd", count: 20)),  // Spotify
            Track(id: "c", title: "C", artist: "x", duration: 1),  // no cover
        ]
        #expect(s.coversToRemember == Self.remembered([1]))
        s.signedIn = false
        #expect(s.coversToRemember.isEmpty)  // signed out: the app forgets them
    }

    /// CLA-415: the next launch brings the song back with Now Playing on top, so its cover is the one
    /// to keep, also when the song changed since the main menu last showed.
    @Test func withASongOnScreenOnlyItsCoverIsKept() {
        var s = mainMenu()
        s.mainArt = [Track(id: "a", title: "A", artist: "x", duration: 1, coverID: Self.cover(1), largeCoverID: Self.large(1))]
        s.extraTracks = [Track(id: "b", title: "B", artist: "x", duration: 1, coverID: Self.cover(2), largeCoverID: Self.large(2)),
                         Track(id: "c", title: "C", artist: "x", duration: 1)]
        s.current = TrackRef(playlist: "", track: "b")
        #expect(s.coversToRemember == Self.remembered([2]))
        s.current = TrackRef(playlist: "", track: "c")  // no cover: the shown ones, as before
        #expect(s.coversToRemember == Self.remembered([1]))
    }

    @Test func aSignOutForgetsTheRememberedCovers() {
        var s = mainMenu()
        send(&s, .coversRemembered(Self.remembered([1, 2])))
        send(&s, .expire)
        #expect(!s.signedIn)
        #expect(s.rememberedArt.isEmpty)
    }
}
