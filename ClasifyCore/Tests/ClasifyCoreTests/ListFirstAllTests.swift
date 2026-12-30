import Foundation
import Testing
@testable import ClasifyCore

/// #1425 part 3: the lists with playlist songs (All, Favorite Songs, a playlist) show their names
/// first too. The album of such a song takes its ID from its cover, so the albums and artists from
/// outside the library come in once, when every cover is known.
@Suite struct ListFirstAllTests {
    typealias Join = LibraryJoinTests
    static let all = Playlist.allSongsID, liked = Playlist.likedSongsID
    static let full = Track.titleOrder(Join.library + Join.playlist)
    static let names = names(of: full)

    /// The songs as they are before Apple gave their covers: the playlist songs' albums have an ID
    /// of the title and the artist.
    static func names(of songs: [Track]) -> [Track] {
        songs.map { song in
            var t = song
            guard song.coverID != nil, !song.id.contains(":i.") else { return t }
            t.coverID = nil; t.largeCoverID = nil; t.coverUnknown = true
            t.album = song.album.map { Album(id: "applemusic:album:" + $0.name + Join.sep + song.artist, name: $0.name, artist: $0.artist) }
            return t
        }
    }

    static func ended(_ list: String, _ tracks: [Track]?) -> Action {
        var landing = tracks.map { CoverLanding(list: list, tracks: $0) } ?? CoverLanding(list: list, step: .ended)
        landing.tracks = tracks
        return .coversFound(landing)
    }
    static func started(_ list: String) -> Action { .coversFound(CoverLanding(list: list, step: .started)) }

    /// The library is in with its covers; the read of All began, as the quiet read of the main menu.
    static func reading(on: Bool = true, screen: Screen = .main) -> AppState {
        var s = Join().state()
        s.listFirstOff = !on
        s.library.removeAll { $0.id == all }
        s.loadedTracks.remove(all); s.readAt[all] = nil
        s.artists = [Playlist(id: "applemusic:artist:1", name: "Joni Mitchell", tracks: [])]; s.artistsLoaded = true
        if screen != .main { s.stack.append(Frame(screen: screen)) }
        s.artReads[all] = 7
        send(&s, started(all), now: 200)
        return s
    }
    static func read(_ tracks: [Track]?) -> Action { .artTracksRead(token: 7, playlist: all, tracks: tracks) }

    /// The names of All in, its covers still on their way.
    static func waiting(screen: Screen = .main) -> AppState {
        var s = reading(screen: screen)
        send(&s, read(names), now: 201)
        return s
    }
    /// As built: All comes with every cover.
    static func plain(screen: Screen = .main) -> AppState {
        var s = reading(on: false, screen: screen)
        send(&s, read(full), now: 201)
        return s
    }

    @Test func theNamesShowAndNoRowMovesWhenTheCoversCome() {
        let songs = Screen.tracks(playlist: Self.all)
        var s = Self.waiting(screen: songs)
        s.top.sel = 3
        s.current = TrackRef(playlist: Self.all, track: Self.full[4].id)
        let before = s
        #expect(s.tracks(in: Self.all).map(\.id) == Self.full.map(\.id) && s.rows(for: s.top).count == Self.plain(screen: songs).rows(for: Frame(screen: songs)).count)
        #expect(send(&s, Self.ended(Self.all, Self.full), now: 210) == [])  // nothing to the player: its queue stays
        #expect(s.rows(for: s.top) == before.rows(for: before.top) && s.top == before.top && s.current == before.current)
        #expect(s.tracks(in: Self.all) == Self.full && !s.tracks(in: Self.all).contains(where: \.coverUnknown))
        #expect(s.readAt[Self.all] == 201)  // no newer read
        #expect(s.coverReads.running.isEmpty && s.coverReads.held.isEmpty)
    }

    @Test func theAlbumsAndArtistsFromOutsideJoinOnceAndTheSelectionStays() {
        var s = Self.waiting(screen: .albums)
        #expect(s.albums == Self.reading().albums && s.artistRows == s.artists)  // the library's own, no album that would change
        s.top.sel = s.albums.firstIndex { $0.name == "Up Your Alley" }!
        let blue = s.albums.firstIndex { $0.name == "Blue" }!
        #expect(blue == 0)
        send(&s, Self.ended(Self.all, Self.full), now: 210)
        let plain = Self.plain(screen: .albums)
        #expect(s.albums == plain.albums && s.artistRows == plain.artistRows && s.artistRows.count > s.artists.count)
        #expect(s.albums[s.top.sel].name == "Up Your Alley")
        #expect(s.albumCovers == plain.albumCovers)
    }

    @Test func aListWhoseCoversFailedStillGivesItsAlbums() {
        var s = Self.waiting()
        send(&s, Self.ended(Self.all, nil), now: 210)
        #expect(!s.outsideWaits && s.albums.contains { $0.name == "F1 The Album" && $0.id != Join.f1Library.id })
    }

    /// All covers in time: the end comes just before the names, with or without the whole list.
    @Test(arguments: [true, false]) func anEndBeforeTheNamesIsNotLost(whole: Bool) {
        var s = Self.reading()
        send(&s, Self.ended(Self.all, whole ? Self.full : nil), now: 201)
        send(&s, Self.read(whole ? Self.names : Self.full), now: 202)
        #expect(s.tracks(in: Self.all) == Self.full && s.albums == Self.plain().albums && !s.outsideWaits)
    }

    @Test func favoriteSongsHoldsOnlyItsOwnAlbumsOut() {
        var s = Self.waiting()
        send(&s, Self.ended(Self.all, Self.full), now: 210)
        let withAll = s.albums
        let song = Join.f1Song("fav", "Fast", "Someone", 1)
        var fav = song
        fav.album = Album(id: Join.picture("Fast", "fa/fast.jpg"), name: "Fast", artist: "Someone")
        s.artReads[Self.liked] = 8
        send(&s, Self.started(Self.liked), now: 220)
        #expect(s.albums == withAll)
        send(&s, .artTracksRead(token: 8, playlist: Self.liked, tracks: Self.names(of: [fav])), now: 221)
        #expect(s.albums == withAll && s.tracks(in: Self.liked).count == 1)
        send(&s, Self.ended(Self.liked, [fav]), now: 222)
        #expect(s.albums.count == withAll.count + 1 && s.albums.contains { $0.id == fav.album?.id })
    }

    @Test func aPlaylistKeepsItsRowsAndDoesNotMakeAllOld() {
        var s = Self.plain()
        s.listFirstOff = false
        s.library.append(Playlist(id: "p", name: "F1", tracks: []))
        var frame = Frame(screen: .tracks(playlist: "p"))
        frame.loading = true; frame.token = 3
        s.stack.append(frame)
        send(&s, Self.started("p"), now: 300)
        send(&s, .tracksLoaded(token: 3, playlist: "p", tracks: Self.names(of: Join.f1Playlist)), now: 301)
        s.top.sel = 2
        let before = s
        send(&s, Self.ended("p", Join.f1Playlist), now: 302)
        #expect(s.tracks(in: "p") == Join.f1Playlist && s.stack == before.stack && s.readAt == before.readAt && s.albums == before.albums)
    }

    /// Cover Flow opened while All was read: it still opens once, with every album (CLA-335).
    @Test func coverFlowsOpenWaitsForTheCoversOfAll() {
        var s = Self.reading(screen: .coverFlow)
        s.top.loading = true
        s.coverFlowHoldAt = 200; s.coverFlowHoldForAll = true
        send(&s, Self.read(Self.names), now: 201)
        #expect(s.top.loading && s.coverFlowHoldAt == 200)
        #expect(!CoverFlowTiny.listsComplete(s))
        send(&s, Self.ended(Self.all, Self.full), now: 202)
        #expect(!s.top.loading && s.coverFlowHoldAt == nil && s.coverFlowAlbums == Self.plain().coverFlowAlbums)
    }

    @Test func theFirstRunWaitsForTheCoversOfAll() {
        AppState.$firstRunFadeOn.withValue(true) {
            var s = Self.reading(screen: .yourMusic)
            s.firstRunBox.value.startAt = 195
            #expect(s.firstRunRuns)
            send(&s, Self.read(Self.names), now: 201)
            #expect(s.firstRunBox.value.allAt == nil)
            send(&s, Self.ended(Self.all, Self.full), now: 203)
            #expect(s.firstRunBox.value.allAt == 203 && !s.firstRunBox.value.allFailed)
            #expect(s.firstRunBox.value.albums.contains { $0.cover == Join.f1Cover })
        }
    }

    /// The first run of a large library: its names come 7 s after Allow and its covers 42 s after it.
    /// "You’re all set" shows at the cap, 12 s, as built. Then the main menu has its library; without
    /// the names first it still waits for it.
    @Test(arguments: [true, false]) func aLargeLibrarysFirstRunOpensTheMenuAtTheSameTime(on: Bool) {
        AppState.$firstRunFadeOn.withValue(true) {
            let run = FirstRunTests(), library = Playlist.libraryID
            var s = run.newPhone()
            s.listFirstOff = !on
            _ = run.allowed(&s)  // Allow at 103
            let read = s.top.token, quiet = s.artReads[Self.all]!
            send(&s, .playlistsRefreshed([run.covered]), Self.started(library), Self.started(Self.all), now: 104)
            let own = Join.library.map { song in
                var t = song
                t.coverID = nil; t.largeCoverID = nil; t.coverUnknown = true
                return t
            }
            if on {
                send(&s, .tracksLoaded(token: read, playlist: library, tracks: own), now: 110)
                send(&s, .artTracksRead(token: quiet, playlist: Self.all, tracks: Self.names), now: 111)
            }
            #expect(s.setupDone == on && s.firstRun.allSetAt == 115 && s.firstRun.exitAt == 116.5)
            send(&s, .tick, now: 116.6)
            #expect(s.stack.map(\.screen) == [.main] && s.firstRun.capped)
            #expect((s.firstRun.lateRead == nil) == on && s.albums.isEmpty == !on)
            // The covers come: the library is whole, as with the switch off.
            if on {
                send(&s, Self.ended(library, Join.library), Self.ended(Self.all, Self.full), now: 145)
            } else {
                send(&s, .tracksLoaded(token: read, playlist: library, tracks: Join.library), now: 145)
                send(&s, .artTracksRead(token: quiet, playlist: Self.all, tracks: Self.full), now: 145)
            }
            #expect(s.setupDone && s.stack.map(\.screen) == [.main] && s.albums == Self.plain().albums)
            let covers = s.albumCovers.filter { $0.key != run.covered.id }  // the first run's own playlist
            #expect(covers == Self.plain().albumCovers && !s.mainArt.isEmpty)
        }
    }

    @Test func aLogOutAndTheSwitchOffLeaveNothing() {
        var s = Self.waiting()
        send(&s, .expire, now: 205)
        let out = s
        send(&s, Self.ended(Self.all, Self.full), now: 210)
        #expect(s == out && !s.outsideWaits)
        var off = Self.plain()
        let before = off
        send(&off, Self.ended(Self.all, Self.names), now: 210)
        #expect(off == before && off.tracks(in: Self.all) == Self.full)
    }
}
