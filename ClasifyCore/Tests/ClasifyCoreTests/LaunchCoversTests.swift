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

    /// Each set that the panel gets from the start on, true for the last song's cover. `saved`: the covers
    /// kept from the last run. `resume`: the service of the last song (nil: none).
    static func sets(_ steps: [Step], saved: [Track] = [song], resume: MusicService? = .appleMusic, albums: [Track] = own, lists: [Playlist] = playlists,
                     end: Double = 3) -> [(song: Bool, count: Int, at: Double)] {
        var s = AppState(platform: .phone)
        s.setupDone = true; s.service = .appleMusic; s.words = .appleMusic
        if let resume { s.resumeWaiting = ResumeSpot(service: resume, list: playlists[0].id, track: song.id, t: 5) }
        send(&s, .coversRemembered(saved.map { RememberedCover(coverID: $0.coverID!, largeCoverID: $0.largeCoverID) }), .launch, now: 1000)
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
                case .albums: read(Playlist.libraryID, albums, now)
                case .all: read(Playlist.allSongsID, albums + [track("Outside")], now)
                case .lists: send(&s, .playlistsRefreshed(lists), now: now)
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

    // MARK: - Starts with other saved covers, or with no last song

    /// The lists in three orders just after the start, and late (their covers not known yet).
    static let landings: [[Step]] = [
        [(0.4, .albums), (0.6, .lists), (0.7, .all)], [(0.4, .all), (0.5, .albums), (0.6, .lists)],
        [(0.4, .lists), (0.5, .albums), (0.6, .all)], [(3.2, .albums), (3.3, .lists), (3.4, .all)],
    ]
    /// Eight covers that the library no longer has, and a mix of three that it has and two that it has not.
    static let gone = (1...mainArtCount).map { track("Old\($0)") }, mixed = Array(own.suffix(3)) + gone.prefix(2)

    /// No last song, or one of the other service: the saved covers, then the library's, once.
    @Test(arguments: [nil, MusicService.spotify]) func withNoSongToComeTheLibrarysCoversTakeOverOnce(resume: MusicService?) {
        for steps in Self.landings {
            for saved in [[Self.song], Self.gone, Self.mixed] {
                let sets = Self.sets(steps, saved: saved, resume: resume, end: 5)
                #expect(sets.map(\.count) == [saved.count, mainArtCount], "\(sets)")
            }
            #expect(Self.sets(steps, saved: [], resume: resume, end: 5).map(\.count) == [mainArtCount])  // nothing saved
        }
    }

    /// The first start after an update from build 210 or before: several main menu covers are saved, and
    /// the last song comes back. One switch, to the song's cover, and none back.
    @Test(arguments: [0.2, 0.45, 1.6]) func afterAnUpdateTheSavedCoversChangeOnceToTheSongs(song: Double) {
        for lists in Self.landings {
            let steps = (lists + [(song, .song)]).sorted { $0.at < $1.at }
            for saved in [Self.gone, Self.mixed] {
                let sets = Self.sets(steps, saved: saved, end: 5)
                #expect(sets.map(\.count) == [saved.count, 1] && sets.last?.song == true, "\(sets)")
            }
        }
    }

    // MARK: - CLA-434: a set with room

    /// Three playlists with their own pictures: fewer covers than a set holds.
    static let pictures = (0..<3).map { Playlist(id: "applemusic:playlist:\($0)", name: "\($0)", tracks: [], trackCount: 1, coverID: "p\($0)") }

    /// A set with fewer than 8 covers takes the covers of the next list, but not inside its own 0.6 s fade:
    /// a library of 2 albums, and a large one whose playlists land just before its albums.
    @Test(arguments: [true, false]) func aSetWithRoomDoesNotChangeInsideItsFade(small: Bool) {
        for steps in Self.landings {
            for saved in [[Self.song], []] {
                let sets = Self.sets(steps, saved: saved, resume: nil, albums: small ? Array(Self.own.prefix(2)) : Self.own,
                                     lists: small ? Self.playlists : Self.pictures, end: 5)
                #expect(sets.last?.count == (small ? 3 : mainArtCount), "\(sets)")  // the late covers do come
                for (a, b) in zip(sets, sets.dropFirst()) where a.at > 0 {
                    #expect(b.at - a.at > 0.65 && b.at - a.at < 0.85, "\(sets)")
                }
            }
        }
    }

    /// With no fade running, the next covers come at once, as before.
    @Test func aSetWithRoomChangesAtOnceAfterItsFade() {
        let sets = Self.sets([(1, .albums), (2, .all)], resume: nil, albums: Array(Self.own.prefix(2)))
        #expect(sets.map(\.count) == [1, 2, 3] && sets.map(\.at) == [0, 1, 2], "\(sets)")
    }

    /// The main menu with a set of 2 that fades in from second 1000.4 on, and the third cover that waits for it.
    static func waiting() -> AppState {
        var s = AppState(platform: .phone)
        s.setupDone = true; s.service = .appleMusic; s.words = .appleMusic
        send(&s, .launch, now: 1000)
        send(&s, .restored(token: s.authAttempt, ok: true), now: 1000)
        for (id, tracks, now) in [(Playlist.libraryID, Array(own.prefix(2)), 1000.4), (Playlist.allSongsID, Array(own.prefix(2)) + [track("Outside")], 1000.5)] {
            if let token = s.artReads[id] { send(&s, .artTracksRead(token: token, playlist: id, tracks: tracks), now: now) }
        }
        s.scrollUntil = 0  // the cover timers alone
        return s
    }

    /// The app sends a tick when the fade has ended, and only while a cover waits for it.
    @Test func theTickIsDueWhenTheFadeEnds() {
        var s = Self.waiting()
        #expect(s.mainArt.count == 2 && s.artHeld)
        let early = s.tickDue(at: 1001), due = s.tickDue(at: 1001.2)
        #expect(!early && due)
        send(&s, .tick, now: 1001.2)
        let later = s.tickDue(at: 1002)  // the last fade ended, and nothing waits
        #expect(s.mainArt.count == 3 && !s.artHeld && !later)
    }

    /// A screen that opens meanwhile ends the wait: no tick stays due, and the menu comes back with all covers.
    @Test func leavingTheMenuEndsTheWait() {
        var s = Self.waiting()
        s.stack.append(Frame(screen: .settings))
        let due = s.tickDue(at: 1002)
        #expect(!due)
        send(&s, .menu, now: 1000.6)
        #expect(s.top.screen == .main && s.mainArt.count == 3 && !s.artHeld)
    }

    /// A cover that has left the library goes at once, also inside the fade.
    @Test func aCoverThatIsGoneDoesNotWait() {
        var s = Self.waiting()
        for id in [Playlist.libraryID, Playlist.allSongsID] {
            s.refreshing.insert(id)
            send(&s, .tracksRefreshed(playlist: id, tracks: [Self.own[0]]), now: 1000.6)
        }
        #expect(s.mainArt.map(\.coverID) == [Self.own[0].coverID])
    }
}
