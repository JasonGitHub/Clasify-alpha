import Foundation
import Testing
@testable import ClasifyCore

/// CLA-452: the play log holds no name and no ID. Known names and IDs go through the forms that every
/// line uses, and through the Store with a fake player; none may show in the log.
@Suite struct PlayLogPrivateTests {
    static let title = "Zebra Lullaby", artist = "Quartz Choir", album = "Velvet Harbour", list = "Road Mango"
    static let songID = "applemusic:song:i.Kx81Zebra", coverID = "https://is1-ssl.mzstatic.com/Velvet/300.jpg"
    static let albumID = "applemusic:album:l.Velvet77", listID = "applemusic:playlist:p.Mango55", entryID = "Entry-9F3C-1440933460"
    static let secrets = [title, artist, album, list, songID, coverID, albumID, listID, entryID,
                          "Zebra", "Quartz", "Velvet", "Mango", "9F3C", "1440933460"]

    private func shows(_ text: String) -> [String] { Self.secrets.filter { text.contains($0) } }

    private func started() -> PlayLog {
        let log = PlayLog()
        log.start()
        return log
    }

    @Test func theFormsOfTheLinesShowNoNameAndNoID() {
        let log = started()
        let error = NSError(domain: "MusicKit.Test.Error", code: 6, userInfo: [NSLocalizedDescriptionKey: "\(Self.title) (\(Self.songID)) failed"])
        log.add("player load 4 track \(log.song(Self.songID)) queue the one song \(PlayLog.title(Self.title))")
        log.add("poll entry \(log.entry(Self.entryID)) as \(log.song(Self.songID))")
        log.add("playlist \(log.playlist(Self.listID)): no song with a cover")
        log.add("player load 4 failed: \(PlayLog.error(error, status: 404))")
        #expect(shows(log.text).isEmpty, "\(log.text)")
    }

    /// The same thing keeps its number, so a line can be matched with another one.
    @Test func theFormsKeepTheOtherFacts() {
        let log = started(), error = NSError(domain: "D", code: 6, userInfo: [NSLocalizedDescriptionKey: "Failed"])
        #expect([log.song("a"), log.song("b"), log.song("a"), log.entry("a"), log.playlist("b")] == ["#1", "#2", "#1", "#1", "#1"])
        #expect(log.entry(nil) == "none" && PlayLog.title(nil) == "-" && PlayLog.title(Self.title) == "title 13 characters")
        #expect(PlayLog.error(error) == "D 6 (text 6 characters)" && PlayLog.error(error, status: 404) == "D 6 status 404 (text 6 characters)")
    }

    /// The play actions, through the Store: the pick, the engine's reports, a failure, the reads.
    @MainActor @Test func theStoresLinesShowNoNameAndNoID() {
        let song = Track(id: Self.songID, title: Self.title, artist: Self.artist, duration: 200, coverID: Self.coverID,
                         album: Album(id: Self.albumID, name: Self.album, artist: Self.artist))
        let mine = Playlist(id: Self.listID, name: Self.list, tracks: [song], coverID: Self.coverID)
        var state = AppState(platform: .phone)
        state.setupDone = true; state.signedIn = true; state.service = .appleMusic; state.words = .appleMusic
        state.library = [mine]; state.loadedTracks = [Self.listID]
        state.stack = [Frame(screen: .main), Frame(screen: .playlists), Frame(screen: .tracks(playlist: Self.listID))]
        let store = Store(player: FakePlayer(), library: FakeLibrary(), state: state, env: Dependencies(now: { 0 }, random: { _ in 0 }))
        let log = started()
        store.playLog = log
        store.send(.select)
        store.send(.trackChanged(Self.songID, playing: true, generation: store.state.playGen))
        store.send(.play); store.send(.play); store.send(.next); store.send(.prev)
        store.send(.playbackFailed("That song can’t play here", generation: store.state.playGen))
        store.send(.trackEnded(generation: store.state.playGen))
        let text = log.text
        #expect(text.contains("send load track") && text.contains("engine track"), "\(text)")
        #expect(shows(text).isEmpty, "\(text)")
    }
}
