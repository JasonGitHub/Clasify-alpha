import Testing
@testable import ClasifyCore

/// CLA-301: the catalog search step takes only the same song.
@Suite struct CatalogSearchMatchTests {
    typealias Found = CatalogSearchMatch.Found

    let found = [
        Found(title: "Song 2", artist: "Blur", album: "Blur"),
        Found(title: "Song 2", artist: "Blur", album: "Best Of"),
        Found(title: "song 2", artist: "BLUR", album: "blur"),
        Found(title: "Song 2 (Live)", artist: "Blur", album: "Blur"),
        Found(title: "Song 2", artist: "Cover Band", album: "Blur"),
    ]

    @Test func theSameTitleAndArtistMatchCaseAside() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSameTitleAndArtistMatchCaseAside") }

        #expect(CatalogSearchMatch.same(title: "Song 2", artist: "blur", in: found) == [0, 1, 2])
    }

    @Test func anAlbumMustHaveTheSameTitleToo() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAlbumMustHaveTheSameTitleToo") }

        #expect(CatalogSearchMatch.same(title: "Song 2", artist: "Blur", album: "Blur", in: found) == [0, 2])
    }

    @Test func noSameSongGivesNothingNotTheFirstResult() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noSameSongGivesNothingNotTheFirstResult") }

        #expect(CatalogSearchMatch.same(title: "Girls & Boys", artist: "Blur", in: found).isEmpty)
        #expect(CatalogSearchMatch.same(title: "Song 2", artist: "Oasis", in: found).isEmpty)
        #expect(CatalogSearchMatch.same(title: "Song 2", artist: "Blur", album: "Parklife", in: found).isEmpty)
        #expect(CatalogSearchMatch.same(title: "Song 2", artist: "Blur", in: []).isEmpty)
    }

    /// CLA-302 round 3: the library add logs both counts, so a log shows when only the album
    /// title stops the match. Same title and artist, but no same album: nothing to add.
    @Test func theAlbumCompareCanLeaveNoneWhereTitleAndArtistHaveSome() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theAlbumCompareCanLeaveNoneWhereTitleAndArtistHaveSome") }

        #expect(CatalogSearchMatch.same(title: "Song 2", artist: "Blur", in: found).count == 3)
        #expect(CatalogSearchMatch.same(title: "Song 2", artist: "Blur", album: "Parklife", in: found).isEmpty)
    }

    @Test func theArtistComparesAccentsAside() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theArtistComparesAccentsAside") }

        let beyonce = [Found(title: "Halo", artist: "Beyoncé", album: nil)]
        #expect(CatalogSearchMatch.same(title: "Halo", artist: "Beyonce", in: beyonce) == [0])
    }

    @Test func theTermIsTheTitleAndTheArtist() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTermIsTheTitleAndTheArtist") }

        #expect(CatalogSearchMatch.term(title: "Song 2", artist: "Blur") == "Song 2 Blur")
        #expect(CatalogSearchMatch.term(title: "Song 2", artist: "") == "Song 2")
    }
}
