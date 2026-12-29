import Testing
@testable import ClasifyCore

/// CLA-415: the main menu's covers at a real iPhone start. The last run's cover (its song's) shows at
/// once; then the last song and the lists land. When the covers are known from the last launches,
/// Albums lands about 0.4 s after the start (a log of build 199), just after the song or before it. Then
/// the panel got a set of the pool and the song's cover again. Since #1438 (build 193) the panel keeps
/// the covers under a fade, so both showed: a second cover came and went, and the pan began again.
@Suite struct LaunchCoversTests {
    enum Answer { case albums, all, lists, song, songGone, songFailed }
    typealias Step = (at: Double, answer: Answer)

    static func track(_ name: String) -> Track {
        Track(id: "applemusic:song:\(name)", title: name, artist: name, duration: 200, coverID: "https://is1-ssl.mzstatic.com/\(name)/300.jpg",
              album: Album(id: "applemusic:album:l.\(name)", name: name, artist: name), largeCoverID: "https://is1-ssl.mzstatic.com/\(name)/800.jpg")
    }
    static let song = track("Last"), own = (1...12).map { track("Own\($0)") }
    static let playlists = [Playlist(id: "applemusic:playlist:A", name: "A", tracks: [])]

    /// Each set that the panel gets from the start on, true for the last song's cover, and the row it is for.
    static func sets(_ steps: [Step], end: Double = 3) -> [(song: Bool, count: Int, at: Double)] {
        var s = AppState(platform: .phone)
        s.setupDone = true; s.service = .appleMusic; s.words = .appleMusic
        s.resumeWaiting = ResumeSpot(service: .appleMusic, list: playlists[0].id, track: song.id, t: 5)
        send(&s, .coversRemembered([RememberedCover(coverID: song.coverID!, largeCoverID: song.largeCoverID)]), .launch, now: 1000)
        send(&s, .restored(token: s.authAttempt, ok: true), now: 1000)
        var sets: [(song: Bool, count: Int, at: Double)] = [], last: [String?] = []
        func look(_ at: Double) {
            guard s.mainArt.map(\.coverID) != last else { return }
            last = s.mainArt.map(\.coverID)
            sets.append((last == [song.coverID], last.count, at))
        }
        func read(_ id: String, _ tracks: [Track], _ now: Double) {
            guard let token = s.artReads[id] else { return }
            send(&s, .artTracksRead(token: token, playlist: id, tracks: tracks), now: now)
        }
        look(0)
        var left = steps[...]
        for step in 1...Int(end * 20) {  // a tick each 0.05 s
            let at = Double(step) / 20, now = 1000 + at
            while let next = left.first, next.at <= at {
                left.removeFirst()
                switch next.answer {
                case .albums: read(Playlist.libraryID, own, now)
                case .all: read(Playlist.allSongsID, own + [track("Outside")], now)
                case .lists: send(&s, .playlistsRefreshed(playlists), now: now)
                case .song: send(&s, .resumeRead(list: playlists[0].id, track: song.id, tracks: [song]), now: now)
                case .songGone: send(&s, .resumeRead(list: playlists[0].id, track: song.id, tracks: []), now: now)
                case .songFailed: send(&s, .resumeRead(list: playlists[0].id, track: song.id, tracks: nil), now: now)
                }
                look(at)
            }
            send(&s, .tick, now: now)
            look(at)
        }
        return sets
    }

    /// The song's cover stays from the first moment on: one set, so its pan never begins again.
    private func stays(_ steps: [Step]) {
        let sets = Self.sets(steps)
        #expect(sets.count == 1 && sets[0].song, "\(sets)")
    }

    /// The covers are not known yet, so the lists wait for the network (build 186's log: 3.2 s).
    @Test func theSongsCoverStaysWhenTheListsLandLater() {
        stays([(0.4, .song), (1.8, .albums), (2, .lists), (2.2, .all)])
    }

    /// Just after the song: `artRow` was still the row on top before Now Playing.
    @Test(arguments: [0.05, 0.15, 0.25]) func theSongsCoverStaysWhenAListLandsRightAfterTheSong(gap: Double) {
        stays([(1, .song), (1 + gap, .albums), (2, .lists), (2.2, .all)])
        stays([(1, .song), (1 + gap, .all), (2, .lists), (2.2, .albums)])
    }

    /// Before the song, whose read takes longer (build 199's log: 1.6 s, from its list).
    @Test(arguments: [0.05, 0.5, 1.2]) func theSongsCoverStaysWhenAListLandsBeforeTheSong(gap: Double) {
        stays([(1, .albums), (1 + gap, .song), (2.5, .lists), (2.6, .all)])
        stays([(1, .all), (1 + gap, .song), (2.5, .lists), (2.6, .albums)])
    }

    /// With no song to come back, the library's covers take over, once.
    @Test(arguments: [Answer.songGone, .songFailed]) func theLibrarysCoversComeWhenTheSongDoesNot(answer: Answer) {
        let sets = Self.sets([(1, .albums), (1.4, answer)])
        #expect(sets.map(\.song) == [true, false] && sets.last?.count == mainArtCount, "\(sets)")
        #expect(sets.last?.at == 1.4)
    }
}
