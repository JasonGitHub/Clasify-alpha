import Testing

@testable import ClasifyCore

/// CLA-313: a song added in this session is "already in" on the next hold.
struct AddedThisSessionTests {
    @Test func aSongAddedIsFoundByEitherID() {
        var added = AddedThisSession()
        #expect(!added.contains(track: "applemusic:song:1762669878", catalog: "1762669878"))
        added.add(track: "applemusic:song:1762669878", catalog: "1762669878")
        #expect(added.contains(track: "applemusic:song:1762669878", catalog: nil))
        #expect(added.contains(track: "applemusic:song:other", catalog: "1762669878"))  // another row of the same song
        #expect(!added.contains(track: "applemusic:song:1762669872", catalog: "1762669872"))  // the Sped Up version
    }

    @Test func aSongWithNoCatalogIDIsKeptByItsTrack() {
        var added = AddedThisSession()
        added.add(track: "applemusic:song:3002", catalog: nil)
        #expect(added.contains(track: "applemusic:song:3002", catalog: "999"))
        #expect(!added.contains(track: "applemusic:song:3003", catalog: nil))
    }

    @Test func logOutClearsIt() {
        var added = AddedThisSession()
        added.add(track: "applemusic:song:1", catalog: "11")
        added.clear()
        #expect(!added.contains(track: "applemusic:song:1", catalog: "11"))
        #expect(added == AddedThisSession())
    }
}
