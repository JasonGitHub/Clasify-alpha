import Testing
@testable import ClasifyCore

/// CLA-259: the popular songs list of an artist has its own ID, which still reads as an artist.
@Suite struct PopularArtistIDTests {
    @Test func theIDKeepsItsArtistAndReadsAsAnArtist() {
        for artist in ["applemusic:artist:r.123", Playlist.outsideArtistID("Steely Dan")] {
            let id = Playlist.popularArtistID(artist)
            #expect(id != artist)
            #expect(Playlist.popularArtistBase(id) == artist)
            #expect(Playlist.isArtistID(id) && Playlist.isHidden(id))
            #expect(Playlist.outsideArtistName(id) == nil)
        }
        #expect(Playlist.popularArtistBase("applemusic:artist:r.123") == nil)
        #expect(Playlist.popularArtistBase(Playlist.outsideArtistID("ABBA")) == nil)
    }
}
