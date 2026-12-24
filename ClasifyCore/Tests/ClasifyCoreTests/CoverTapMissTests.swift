import Testing
@testable import ClasifyCore

/// #1340 (log only): the play log line when Now Playing's cover takes no tap, and the cases where
/// a song of an album that Cover Flow shows still finds no album (`coverFlowAlbumID(of:)`).
@Suite struct CoverTapMissTests {
    let clouds = CoverTapTests.clouds
    static let fav = "spotify:playlist:fav"

    /// Now Playing plays `song` from a playlist (as Favorite Songs: its own row, not in Cover
    /// Flow), over the main menu; Cover Flow shows the ten albums, Clouds (index 5) with c2, c3.
    /// `picture`: the cover picture place of Clouds' library songs.
    func playing(_ song: Track, picture: String? = nil) -> AppState {
        var s = CoverTapTests().nowPlayingC3()
        if let picture {
            for i in s.library[0].tracks.indices where s.library[0].tracks[i].album?.id == clouds {
                s.library[0].tracks[i].coverID = Self.cover(picture)
            }
        }
        s.library.append(Playlist(id: Self.fav, name: "Favorite Songs", tracks: [song]))
        s.loadedTracks.insert(Self.fav)
        s.current = TrackRef(playlist: Self.fav, track: song.id)
        return s
    }

    static func cover(_ place: String) -> String { "https://is1-ssl.mzstatic.com/image/thumb/\(place)/300x300bb.jpg" }

    /// The album ID Apple Music reads give a song that is not in the library (CLA-333).
    static func outside(_ title: String, _ place: String) -> String {
        "applemusic:album:" + OutsideAlbum.key(title: title, artist: "Soloist", cover: cover(place))
    }

    func steps(_ s: AppState) -> CoverTapMiss.Steps? {
        if case .notShown(let steps) = s.coverTapMiss { return steps }
        return nil
    }

    @Test func eachReasonHasItsLine() {
        // The cover takes the tap, or Now Playing does not show: no line.
        var s = CoverTapTests().nowPlayingC3()
        #expect(s.coverTapAlbum != nil && s.coverTapMiss == nil)
        s.stack.removeLast()
        #expect(s.coverTapMiss == nil)
        // The service has no tap.
        s = CoverTapTests().nowPlayingC3()
        s.words.coverOpensAlbum = false
        #expect(s.coverTapMiss == .serviceHasNoTap)
        #expect(s.coverTapMiss?.line == "cover tap: none, the service has no tap")
        // The screens under Now Playing do not start at the main menu.
        s = CoverTapTests().nowPlayingC3()
        s.stack.removeFirst()
        #expect(s.coverTapMiss == .notFromMain)
        #expect(s.coverTapMiss?.line == "cover tap: none, the screens under Now Playing do not start at the main menu")
        // The song has no album.
        s = playing(Track(id: "f1", title: "f1", artist: "a", duration: 100))
        #expect(s.coverTapMiss == .noAlbum)
        #expect(s.coverTapMiss?.line == "cover tap: none, the song has no album")
        // An album Cover Flow does not show at all: every step finds none.
        s = playing(Track(id: "f1", title: "f1", artist: "z", duration: 100, album: Album(id: "made:rain", name: "Rain")))
        #expect(steps(s) == CoverTapMiss.Steps(library: .none, moved: .none, nameArtist: .none, albumArtist: .noKey, titlePicture: .noKey))
        #expect(s.coverTapMiss?.line == "cover tap: none, own album not in Cover Flow; library join none, moved entry none, "
            + "name+artist join none; not tried: album artist join no key, title+picture no key")
    }

    @Test func theLineComesOncePerSong() {
        var log = CoverTapMissLog()
        var s = CoverTapTests().nowPlayingC3()
        s.words.coverOpensAlbum = false
        #expect(log.line(for: s) == "cover tap: none, the service has no tap")
        #expect(log.line(for: s) == nil)  // the same song again
        s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t0")
        #expect(log.line(for: s) != nil)  // the next song
        s.words.coverOpensAlbum = true
        #expect(log.line(for: s) == nil)  // its cover takes the tap now
    }

    @Test func noLineWhileTheAlbumsListIsUnread() {
        // A restart: the resumed song's own list is read before the albums list.
        var log = CoverTapMissLog()
        var s = playing(Track(id: "f1", title: "f1", artist: "Soloist", duration: 100,
                              album: Album(id: "made:clouds", name: "Clouds", artist: "a")))
        s.loadedTracks.remove(s.albumsList)
        #expect(log.line(for: s) == nil)
        s.loadedTracks.insert(s.albumsList)
        #expect(log.line(for: s)?.contains("album artist join shown") == true)  // the true line, once read
        #expect(log.line(for: s) == nil)
    }

    @Test func theSameTitleAndPictureFindsTheAlbumWhateverTheArtist() {
        // As build 181's working Favorite Songs songs: a catalog song keyed by title and picture
        // joins the library album with that title and picture (the moved entry step).
        let song = Track(id: "f1", title: "c9", artist: "Soloist", duration: 100, coverID: Self.cover("P"),
                         album: Album(id: Self.outside("Clouds", "P"), name: "Clouds"))
        let s = playing(song, picture: "P")
        #expect(s.coverTapAlbum?.id == clouds && s.coverTapMiss == nil)
    }

    /// Case 1 (#1340's shape: a classical piece): the song's artist line (the performers) is not
    /// the artist line of any library song of the album, and its album artist (the composer)
    /// would match, but `coverFlowAlbumID(of:)` does not try the album artist. No picture key.
    @Test func caseAlbumArtistMatchesButTheSongsArtistLineDoesNot() {
        let song = Track(id: "f1", title: "Op. 10 No. 3", artist: "Soloist", duration: 100,
                         album: Album(id: "made:clouds", name: "Clouds", artist: "a"))
        let s = playing(song)
        #expect(steps(s) == CoverTapMiss.Steps(library: .none, moved: .none, nameArtist: .none, albumArtist: .shown, titlePicture: .noKey))
        withKnownIssue("#1340 case 1: the album artist join is not tried") {
            #expect(s.coverTapAlbum?.id == clouds)
        }
    }

    /// Case 2: the same title, but the song's cover picture is another one than the library
    /// songs' (a per-track picture, as classical releases can have, or a new picture), and the
    /// artist lines differ: neither the title+picture nor the name+artist join finds it.
    @Test func caseAnotherPictureAndAnotherArtistLine() {
        let song = Track(id: "f1", title: "Op. 10 No. 3", artist: "Soloist", duration: 100, coverID: Self.cover("Q"),
                         album: Album(id: Self.outside("Clouds", "Q"), name: "Clouds", artist: "a"))
        let s = playing(song, picture: "P")
        #expect(steps(s) == CoverTapMiss.Steps(library: .none, moved: .none, nameArtist: .none, albumArtist: .shown, titlePicture: .none))
        withKnownIssue("#1340 case 2: another picture and another artist line") {
            #expect(s.coverTapAlbum?.id == clouds)
        }
    }

    /// Case 3: the catalog's album name has an edition part ("(Deluxe Edition)", " - EP") that the
    /// library album's name has not, or the other way round. No join compares names loosely.
    @Test func caseAnEditionPartInTheName() {
        let song = Track(id: "f1", title: "c9", artist: "a", duration: 100,
                         album: Album(id: "made:clouds-deluxe", name: "Clouds (Deluxe Edition)", artist: "a"))
        let s = playing(song)
        #expect(steps(s) == CoverTapMiss.Steps(library: .none, moved: .none, nameArtist: .none, albumArtist: .none, titlePicture: .noKey))
        withKnownIssue("#1340 case 3: an edition part in the album name") {
            #expect(s.coverTapAlbum?.id == clouds)
        }
    }
}
