import Testing
@testable import ClasifyCore

/// CLA-333 (plan b, build 101: "Colors of Bach" 3 times): playlist songs with no picture of their
/// own take the picture of their catalog cover, so one release is one album; the key is fixed for
/// the run; an old artist-line ID finds the album it moved to.
@Suite struct OutsideAlbumKeysTests {
    static let sep = "\u{1F}"
    static func cover(_ place: String) -> String { "https://is1-ssl.mzstatic.com/image/thumb/Music/\(place)/300x300bb.jpg" }
    static let bach = cover("aa/bb/bach.jpg")
    static let lines = ["Eldbjørg Hemsing & Norwegian String Quintet", "Eldbjørg Hemsing, Louisa Tuck & Tim Allhoff",
                        "Eldbjørg Hemsing, Norwegian String Quintet"]

    // MARK: The key

    @Test func oneReleaseWithThreeArtistLinesIsOneAlbumByItsCatalogPicture() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) oneReleaseWithThreeArtistLinesIsOneAlbumByItsCatalogPicture") }

        var keys = OutsideAlbumKeys()
        let made = Self.lines.enumerated().map { i, line in
            keys.key(song: "s\(i)", title: "Colors of Bach", artist: line, own: nil, catalog: Self.bach, catalogExact: true)
        }
        #expect(Set(made).count == 1)
        #expect(made[0] == "Colors of Bach" + Self.sep + OutsideAlbum.pictureMark + "image/thumb/Music/aa/bb/bach.jpg")
    }

    /// Build 101, 21:10 JST: "48° North. Caldara, from Venice to Vienna" showed twice: one song
    /// had its own picture (picture key), another had only a `musicKit://` artwork (artist-line
    /// key). The second takes its catalog cover's picture, so both are one album. The entry shows
    /// the first song's artist line: the two lines share no name (`OutsideAlbum.artist`).
    @Test func aSongWithItsOwnPictureAndOneWithOnlyACatalogCoverAreOneAlbum() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongWithItsOwnPictureAndOneWithOnlyACatalogCoverAreOneAlbum") }

        var keys = OutsideAlbumKeys()
        let title = "48° North. Caldara, from Venice to Vienna"
        let own = "https://is4-ssl.mzstatic.com/image/thumb/Music/dd/ee/north.jpg/640x640bb.jpg"
        let catalog = "https://is1-ssl.mzstatic.com/image/thumb/Music/dd/ee/north.jpg/300x300bb.jpg"
        let one = keys.key(song: "n1", title: title, artist: "The BanXhies", own: own, catalog: nil, catalogExact: false)
        let two = keys.key(song: "n2", title: title, artist: "Suzanne Wolff & Louise Acabo", own: nil, catalog: catalog, catalogExact: true)
        #expect(one == two)
        #expect(OutsideAlbum.artist(["Suzanne Wolff & Louise Acabo", "The BanXhies"]) == "Suzanne Wolff & Louise Acabo")
    }

    @Test func twoAlbumsWithOneTitleAndOneArtistStayTwo() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) twoAlbumsWithOneTitleAndOneArtistStayTwo") }

        var keys = OutsideAlbumKeys()
        let one = keys.key(song: "a", title: "Live", artist: "Band", own: nil, catalog: Self.cover("1/live.jpg"), catalogExact: true)
        let two = keys.key(song: "b", title: "Live", artist: "Band", own: nil, catalog: Self.cover("2/live.jpg"), catalogExact: true)
        #expect(one != two)
    }

    @Test func aCoverOfAnotherReleaseOfTheRecordingDoesNotCount() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCoverOfAnotherReleaseOfTheRecordingDoesNotCount") }

        var keys = OutsideAlbumKeys()
        let key = keys.key(song: "a", title: "Aja", artist: "Steely Dan", own: nil, catalog: Self.bach, catalogExact: false)
        #expect(key == "Aja" + Self.sep + "Steely Dan")
    }

    @Test func theSongsOwnPictureComesFirst() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theSongsOwnPictureComesFirst") }

        var keys = OutsideAlbumKeys()
        let key = keys.key(song: "a", title: "T", artist: "A", own: Self.cover("own/x.jpg"), catalog: Self.bach, catalogExact: true)
        #expect(key == "T" + Self.sep + OutsideAlbum.pictureMark + "image/thumb/Music/own/x.jpg")
    }

    @Test func aKeyNeverFlipsBackWhenALaterReadHasNoCatalogCover() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aKeyNeverFlipsBackWhenALaterReadHasNoCatalogCover") }

        var keys = OutsideAlbumKeys()
        let first = keys.key(song: "s1", title: "Colors of Bach", artist: Self.lines[1], own: nil, catalog: Self.bach, catalogExact: true)
        let failed = keys.key(song: "s1", title: "Colors of Bach", artist: Self.lines[1], own: nil, catalog: nil, catalogExact: false)
        #expect(failed == first)
        // A song never seen with a picture keeps the artist line.
        let other = keys.key(song: "s9", title: "Colors of Bach", artist: Self.lines[1], own: nil, catalog: nil, catalogExact: false)
        #expect(other == "Colors of Bach" + Self.sep + Self.lines[1])
    }

    @Test func logOutForgetsTheKeys() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) logOutForgetsTheKeys") }

        var keys = OutsideAlbumKeys()
        _ = keys.key(song: "s1", title: "T", artist: "A", own: nil, catalog: Self.bach, catalogExact: true)
        keys.forgetAll()
        #expect(keys.key(song: "s1", title: "T", artist: "A", own: nil, catalog: nil, catalogExact: false) == "T" + Self.sep + "A")
    }

    // MARK: Builds off the main thread (way A, PR 3)

    static func pictureKey(_ keys: inout OutsideAlbumKeys, _ song: String, _ picture: String) -> String {
        keys.key(song: song, title: "T", artist: "A", own: nil, catalog: Self.cover(picture), catalogExact: true)
    }
    static func keyNow(_ keys: inout OutsideAlbumKeys, _ song: String) -> String {
        keys.key(song: song, title: "T", artist: "A", own: nil, catalog: nil, catalogExact: false)
    }

    /// Two reads make songs at the same time, each on its own copy: both copies' keys join.
    @Test func twoBuildsFromOneCopyKeepBothKeys() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) twoBuildsFromOneCopyKeepBothKeys") }

        var keys = OutsideAlbumKeys()
        let base = keys
        var one = base, two = base
        let a = Self.pictureKey(&one, "a", "1/a.jpg")
        let b = Self.pictureKey(&two, "b", "2/b.jpg")
        keys.take(one, since: base)
        keys.take(two, since: base)
        #expect(Self.keyNow(&keys, "a") == a)
        #expect(Self.keyNow(&keys, "b") == b)
    }

    /// A key that another build fixed meanwhile stays: an older copy does not write it back.
    @Test func anOlderCopyDoesNotUndoANewerKey() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOlderCopyDoesNotUndoANewerKey") }

        var keys = OutsideAlbumKeys()
        _ = Self.pictureKey(&keys, "a", "1/a.jpg")
        let base = keys
        var slow = base, fast = base
        _ = Self.pictureKey(&slow, "b", "2/b.jpg")  // the slow build fixes another song only
        let newer = Self.pictureKey(&fast, "a", "3/a.jpg")
        keys.take(fast, since: base)
        keys.take(slow, since: base)
        #expect(Self.keyNow(&keys, "a") == newer)
    }

    /// Codex on #1095: two builds fix the same song with different pictures; the first to join wins.
    @Test func aSecondBuildDoesNotOverwriteASongTheFirstJoined() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSecondBuildDoesNotOverwriteASongTheFirstJoined") }

        var keys = OutsideAlbumKeys()
        let base = keys
        var first = base, second = base
        let joined = Self.pictureKey(&first, "a", "1/a.jpg")
        _ = Self.pictureKey(&second, "a", "2/a.jpg")
        keys.take(first, since: base)
        keys.take(second, since: base)
        #expect(Self.keyNow(&keys, "a") == joined)
    }

    /// CTO on #1095: a song with no picture in this read takes the key it had before. If another
    /// build fixed its picture key after this copy was taken, a serial make would give that key:
    /// `take` gives it back, so the caller can put it on the song.
    @Test func aSongWithNoPictureGetsTheKeyAnotherBuildFixedMeanwhile() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongWithNoPictureGetsTheKeyAnotherBuildFixedMeanwhile") }

        var keys = OutsideAlbumKeys()
        let base = keys
        var slow = base, fast = base
        slow.fellBack = []
        let stale = Self.keyNow(&slow, "a")  // no picture in this read
        #expect(stale == "T" + Self.sep + "A")
        let picture = Self.pictureKey(&fast, "a", "1/a.jpg")
        keys.take(fast, since: base)
        #expect(keys.take(slow, since: base) == ["a": picture])
    }

    @Test func aSongWithNoPictureAndNoNewerKeyNeedsNoFix() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongWithNoPictureAndNoNewerKeyNeedsNoFix") }

        var keys = OutsideAlbumKeys()
        _ = Self.pictureKey(&keys, "a", "1/a.jpg")
        let base = keys
        var build = base
        build.fellBack = []
        _ = Self.keyNow(&build, "a")  // the copy already had the picture key
        _ = Self.keyNow(&build, "b")  // no key anywhere
        #expect(keys.take(build, since: base).isEmpty)
    }

    /// A log out while a build runs: its keys are from the last account and do not join.
    @Test func aBuildFromBeforeALogOutJoinsNothing() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aBuildFromBeforeALogOutJoinsNothing") }

        var keys = OutsideAlbumKeys()
        let base = keys
        var build = base
        _ = Self.pictureKey(&build, "a", "1/a.jpg")
        keys.forgetAll()
        keys.take(build, since: base)
        #expect(Self.keyNow(&keys, "a") == "T" + Self.sep + "A")
    }

    // MARK: Old IDs (resume spot, open album panel)

    static let prefix = "applemusic:album:"
    static let joined = prefix + "Colors of Bach" + sep + OutsideAlbum.pictureMark + "Music/aa/bb/bach.jpg"
    static func old(_ line: String) -> String { prefix + "Colors of Bach" + sep + line }
    static let tracks: [Track] = lines.enumerated().map { i, line in
        Track(id: "applemusic:song:\(i)", title: "\(i)", artist: line, duration: 100,
              album: Album(id: joined, name: "Colors of Bach", artist: line))
    } + [Track(id: "applemusic:song:x", title: "x", artist: lines[0], duration: 100,
               album: Album(id: prefix + "Colors of Light" + sep + OutsideAlbum.pictureMark + "Music/cc/light.jpg",
                            name: "Colors of Light", artist: lines[0]))]

    @Test func anOldArtistLineIDMovesToTheJoinedAlbum() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anOldArtistLineIDMovesToTheJoinedAlbum") }

        #expect(OutsideAlbum.moved(Self.old(Self.lines[1]), in: Self.tracks) == Self.joined)
        #expect(OutsideAlbum.moved(Self.old("Someone Else"), in: Self.tracks) == nil)
        #expect(OutsideAlbum.moved(Self.joined, in: Self.tracks) == nil)  // a picture ID never moves
        #expect(OutsideAlbum.moved("spotify:album:4aawyAB9vmqN3uQ7FjRGTy", in: Self.tracks) == nil)
    }

    /// The resume spot and an open album panel ask for the songs of the ID they saved.
    @Test func aSavedOldIDFindsEverySongOfTheJoinedAlbum() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSavedOldIDFindsEverySongOfTheJoinedAlbum") }

        #expect(OutsideAlbum.songs(of: Self.old(Self.lines[2]), in: Self.tracks) == [0, 1, 2])
        #expect(OutsideAlbum.songs(of: Self.joined, in: Self.tracks) == [0, 1, 2])
        #expect(OutsideAlbum.songs(of: Self.old("Someone Else"), in: Self.tracks).isEmpty)
    }

    /// CTO on #916: a resume spot saved with the picture key in an earlier run is read at app
    /// start, before this run knows any catalog cover: the songs still key by their artist lines.
    @Test func aPictureIDNoSongCarriesYetFindsTheSongsWithItsTitleAndNoPicture() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aPictureIDNoSongCarriesYetFindsTheSongsWithItsTitleAndNoPicture") }

        let start = Self.lines.enumerated().map { i, line in
            Track(id: "applemusic:song:\(i)", title: "\(i)", artist: line, duration: 100,
                  album: Album(id: Self.old(line), name: "Colors of Bach", artist: line))
        } + [Track(id: "applemusic:song:x", title: "x", artist: "Other", duration: 100,
                   album: Album(id: Self.prefix + "Colors of Bach" + Self.sep + OutsideAlbum.pictureMark + "Music/zz/other.jpg",
                                name: "Colors of Bach", artist: "Other")),  // another release, with a picture
           Track(id: "applemusic:song:y", title: "y", artist: Self.lines[0], duration: 100,
                 album: Album(id: Self.prefix + "Colors of Light" + Self.sep + Self.lines[0], name: "Colors of Light", artist: Self.lines[0]))]
        #expect(OutsideAlbum.songs(of: Self.joined, in: start).isEmpty)
        #expect(OutsideAlbum.sameTitle(Self.joined, in: start) == [0, 1, 2])
        #expect(OutsideAlbum.sameTitle(Self.old(Self.lines[0]), in: start).isEmpty)  // not a picture ID
    }

    /// Codex on #916: two releases with one title; the cover read worked for the other one only.
    /// The saved album's songs, still with no picture, stand in for it.
    @Test func afterAPartialCoverReadTheSongsWithNoPictureStandIn() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) afterAPartialCoverReadTheSongsWithNoPictureStandIn") }

        let after = Self.lines.enumerated().map { i, line in
            Track(id: "applemusic:song:\(i)", title: "\(i)", artist: line, duration: 100,
                  album: Album(id: Self.old(line), name: "Colors of Bach", artist: line))
        } + [Track(id: "applemusic:song:x", title: "x", artist: "Other", duration: 100,
                   album: Album(id: Self.prefix + "Colors of Bach" + Self.sep + OutsideAlbum.pictureMark + "Music/zz/other.jpg",
                                name: "Colors of Bach", artist: "Other"))]
        #expect(OutsideAlbum.afterCoverRead(Self.joined, in: after) == [0, 1, 2])
        #expect(OutsideAlbum.afterCoverRead(Self.joined, in: Self.tracks) == [0, 1, 2])  // found by its ID
    }

    @Test func anIDThatStillHasSongsKeepsThem() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anIDThatStillHasSongsKeepsThem") }

        let line = Self.old(Self.lines[0])
        let mixed = Self.tracks + [Track(id: "applemusic:song:y", title: "y", artist: Self.lines[0], duration: 100,
                                         album: Album(id: line, name: "Colors of Bach", artist: Self.lines[0]))]
        #expect(OutsideAlbum.songs(of: line, in: mixed) == [4])
    }

    // MARK: Cover Flow

    /// When the middle album's ID moves (a failed catalog read, then a good reread), Cover Flow
    /// stays on that album, not on the same place in the list.
    @Test func coverFlowStaysOnTheAlbumWhoseIDMoved() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) coverFlowStaysOnTheAlbumWhoseIDMoved") }

        let blue = Track(id: "applemusic:song:b", title: "b", artist: "Joni Mitchell", duration: 100,
                         album: Album(id: Self.prefix + "l.blue", name: "Blue", artist: "Joni Mitchell"))
        let zed = Track(id: "applemusic:song:z", title: "z", artist: "Zed", duration: 100,
                        album: Album(id: Self.prefix + "Zed" + Self.sep + "Zed", name: "Zed", artist: "Zed"))
        let before = [blue] + Self.lines.enumerated().map { i, line in
            Track(id: "applemusic:song:\(i)", title: "\(i)", artist: line, duration: 100,
                  album: Album(id: Self.old(line), name: "Colors of Bach", artist: line))
        } + [zed]
        let after = [blue] + Self.tracks.prefix(3) + [zed]
        var s = AppState(platform: .phone)
        s.setupDone = true; s.signedIn = true
        s.service = .appleMusic; s.words = .appleMusic
        s.coverFlowShows = .albumsOnly
        s.library.append(Playlist(id: Playlist.libraryID, name: "", tracks: [blue]))
        s.loadedTracks.insert(Playlist.libraryID); s.readAt[Playlist.libraryID] = 100
        s.library.append(Playlist(id: Playlist.allSongsID, name: "", tracks: before))
        s.loadedTracks.insert(Playlist.allSongsID); s.readAt[Playlist.allSongsID] = 100
        s.stack = [Frame(screen: .main), Frame(screen: .coverFlow)]
        let middle = Self.old(Self.lines[1])
        s.top.sel = s.coverFlowAlbums.firstIndex { $0.id == middle } ?? -1
        s.coverFlowAlbum = middle
        #expect(s.top.sel == 2 && s.coverFlowAlbums.count == 5)
        s.refreshing.insert(Playlist.allSongsID)
        send(&s, .tracksRefreshed(playlist: Playlist.allSongsID, tracks: after))
        #expect(s.coverFlowAlbums.count == 3)
        #expect(s.coverFlowAlbums[s.top.sel].id == Self.joined)  // the same index (2) would be Zed
        #expect(s.coverFlowAlbum == Self.joined)
    }
}
