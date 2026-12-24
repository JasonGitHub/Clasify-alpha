import Foundation
import Testing
@testable import ClasifyCore

/// `LibraryKey` matches one Apple Music library song across two lists with different IDs.
@Suite struct LibraryKeyTests {
    @Test func caseAccentsAndSpacesDoNotCount() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) caseAccentsAndSpacesDoNotCount") }

        #expect(LibraryKey.of(title: "Café ", artist: "BAND", album: "Ａlbum")
            == LibraryKey.of(title: "cafe", artist: "band", album: "album"))
    }

    @Test func eachPartCounts() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) eachPartCounts") }

        let key = LibraryKey.of(title: "Song", artist: "Band", album: "One")
        #expect(key != LibraryKey.of(title: "Song", artist: "Band", album: "Two"))
        #expect(key != LibraryKey.of(title: "Song", artist: "Other", album: "One"))
        #expect(key != LibraryKey.of(title: "Song", artist: "Band", album: nil))
        // The parts stay apart: "ab" + "c" is not "a" + "bc".
        #expect(LibraryKey.of(title: "ab", artist: "c", album: nil) != LibraryKey.of(title: "a", artist: "bc", album: nil))
    }

    @Test func anAppleTemplateIsFilledAndChecked() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anAppleTemplateIsFilledAndChecked") }

        #expect(CoverURL.apple(template: "https://is1-ssl.mzstatic.com/image/thumb/a/{w}x{h}{c}.{f}", size: 300)
            == "https://is1-ssl.mzstatic.com/image/thumb/a/300x300bb.jpg")
        #expect(CoverURL.apple(template: "https://is1-ssl.mzstatic.com/image/thumb/a/{w}x{h}bb.jpg", size: 640)
            == "https://is1-ssl.mzstatic.com/image/thumb/a/640x640bb.jpg")
        #expect(CoverURL.apple(template: "http://is1-ssl.mzstatic.com/a/{w}x{h}bb.jpg", size: 300) == nil)
        #expect(CoverURL.apple(template: "https://example.com/a/{w}x{h}bb.jpg", size: 300) == nil)
        #expect(CoverURL.apple(template: "musicKit://artwork/a", size: 300) == nil)
    }

    /// CLA-220: the Artwork URL forms that a song or a playlist can have, and which give a cover.
    @Test func eachArtworkURLFormGivesACoverOrNone() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) eachArtworkURLFormGivesACoverOrNone") }

        func cover(_ url: String, _ size: Int = 300) throws -> String? { CoverURL.artwork(try #require(URL(string: url)), size: size) }
        // A catalog item: the https mzstatic URL itself.
        let catalog = "https://is1-ssl.mzstatic.com/image/thumb/Music/a/300x300bb.jpg"
        #expect(try cover(catalog) == catalog)
        // A library item with Apple's server address in `aat`: that address, filled for the size.
        let aat = "https%3A%2F%2Fis1-ssl.mzstatic.com%2Fimage%2Fthumb%2Fa%2F%7Bw%7Dx%7Bh%7Dbb.jpg"
        #expect(try cover("musicKit://artwork/transient/300x300?aat=\(aat)", 640)
            == "https://is1-ssl.mzstatic.com/image/thumb/a/640x640bb.jpg")
        // A library item with only a local file (`fat`), such as a playlist's own mosaic: none,
        // so Cover Flow shows the no-cover square.
        #expect(try cover("musicKit://artwork/transient/300x300?fat=%2Ftmp%2Fa.jpg") == nil)
        #expect(try cover("musicKit://artwork/transient/300x300") == nil)
        // Any other server or scheme: none.
        #expect(try cover("http://is1-ssl.mzstatic.com/a/300x300bb.jpg") == nil)
        #expect(try cover("https://example.com/a/300x300bb.jpg") == nil)
        #expect(try cover("musicKit://artwork/a?aat=https%3A%2F%2Fexample.com%2Fa.jpg") == nil)
    }

    @Test func aPlaylistKeepsItsCovers() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPlaylistKeepsItsCovers") }

        let p = Playlist(id: "applemusic:playlist:p", name: "Road", tracks: [], coverID: "s", largeCoverID: "l")
        #expect(p.coverID == "s" && p.largeCoverID == "l")
        #expect(Playlist(id: "x", name: "", tracks: []).coverID == nil)
    }
}
