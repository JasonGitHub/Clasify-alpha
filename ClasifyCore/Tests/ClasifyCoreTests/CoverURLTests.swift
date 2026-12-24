import Foundation
import Testing
@testable import ClasifyCore

@Test func coverURLAllowsOnlySpotifysCDNAndApplesImageServer() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverURLAllowsOnlySpotifysCDNAndApplesImageServer") }

    let spotify = String(repeating: "ab", count: 20)
    #expect(CoverURL.url(for: spotify)?.absoluteString == "https://i.scdn.co/image/\(spotify)")
    let apple = "https://is1-ssl.mzstatic.com/image/thumb/Music/x/300x300bb.jpg"
    #expect(CoverURL.url(for: apple)?.absoluteString == apple)
    #expect(CoverURL.url(for: "HTTPS://IS1-SSL.MZSTATIC.COM/a.jpg") != nil)
    for refused in [
        "http://is1-ssl.mzstatic.com/a.jpg",  // not https
        "https://mzstatic.com.example.com/a.jpg", "https://evilmzstatic.com/a.jpg", "https://example.com/a.jpg",
        "https://user@is1-ssl.mzstatic.com/a.jpg", "https://is1-ssl.mzstatic.com:8443/a.jpg",
        "file:///tmp/a.jpg", "abc", "", String(repeating: "g", count: 40),
    ] {
        #expect(CoverURL.url(for: refused) == nil, "\(refused)")
    }
}

/// CLA-220: an Apple Music editorial playlist in the library gets its cover from the catalog playlist.
@Test func aLibraryPlaylistNamesItsCatalogPlaylist() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLibraryPlaylistNamesItsCatalogPlaylist") }

    #expect(CatalogPlaylist.id(playParameters: ["id": "p.abc", "kind": "playlist", "isLibrary": true, "globalId": "pl.u-123"]) == "pl.u-123")
    #expect(CatalogPlaylist.id(playParameters: ["id": "p.abc", "catalogId": "pl.9f8e"]) == "pl.9f8e")
    #expect(CatalogPlaylist.id(playParameters: ["id": "p.abc", "kind": "playlist", "isLibrary": true]) == nil)  // made by the user
    #expect(CatalogPlaylist.id(playParameters: ["globalId": "1440818839"]) == nil)  // not a playlist ID
    #expect(CatalogPlaylist.id(playParameters: ["globalId": 5]) == nil)
}

/// CLA-235: the catalog playlists' cover templates come from the Apple Music API's answer, and
/// fill to an address that `CoverURL` allows.
@Test func catalogPlaylistCoversComeFromTheAPIAnswer() throws {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) catalogPlaylistCoversComeFromTheAPIAnswer") }

    let answer = """
    {"data": [
      {"id": "pl.a1", "type": "playlists", "attributes": {"name": "Pure Focus",
        "artwork": {"width": 1080, "height": 1080, "url": "https://is1-ssl.mzstatic.com/image/thumb/Features/v4/ab/cd/x.jpg/{w}x{h}cc.jpg"}}},
      {"id": "pl.b2", "type": "playlists", "attributes": {"name": "No Art"}},
      {"id": "pl.c3", "type": "playlists"}
    ]}
    """
    let templates = CatalogPlaylist.artworkTemplates(fromResponse: Data(answer.utf8))
    #expect(templates.keys.sorted() == ["pl.a1"])
    let template = try #require(templates["pl.a1"])
    #expect(CoverURL.apple(template: template, size: 300) == "https://is1-ssl.mzstatic.com/image/thumb/Features/v4/ab/cd/x.jpg/300x300cc.jpg")
    #expect(CatalogPlaylist.artworkTemplates(fromResponse: Data("not json".utf8)).isEmpty)
    #expect(CatalogPlaylist.artworkTemplates(fromResponse: Data(#"{"errors": []}"#.utf8)).isEmpty)
}
