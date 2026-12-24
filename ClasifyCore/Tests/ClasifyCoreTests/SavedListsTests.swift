import Foundation
import Testing
@testable import ClasifyCore

/// Saved library lists (Jason 15:34 JST 12-19): the model, the write rules and the file
/// (`SavedLists`, `SavedListWrites`, `SavedListsFile`). The iPhone wiring: `PhoneSavedLists`.
@Suite struct SavedListsTests {
    static func small(_ c: String) -> String { "https://is1-ssl.mzstatic.com/image/thumb/Music/\(c)/300x300bb.jpg" }
    static func large(_ c: String) -> String { "https://is1-ssl.mzstatic.com/image/thumb/Music/\(c)/640x640bb.jpg" }
    static let albumA = Album(id: "applemusic:album:a", name: "A", artist: "x")
    static let albumB = Album(id: "applemusic:album:b", name: "B")
    static func song(_ id: String, _ c: String?, _ album: Album? = albumA, _ n: Int? = 1, disc: Int? = nil,
                     artists: [ArtistRef] = []) -> Track {
        Track(id: id, title: "t \(id)", artist: "x", duration: 100.25, coverID: c.map(small), album: album, disc: disc,
              number: n, largeCoverID: c.map(large), artists: artists)
    }
    static let a1 = song("a1", "a", albumA, 1, disc: 1, artists: [ArtistRef(id: "r1", name: "R")])
    static let a2 = song("a2", "a", albumA, 2)
    static let b1 = song("b1", "b", albumB, 1)
    static let c1 = song("c1", nil, nil, nil)

    static let albums = Playlist(id: Playlist.libraryID, name: "Albums", tracks: [a1, a2, b1])
    static let all = Playlist(id: Playlist.allSongsID, name: "All", tracks: [a1, a2, b1, c1])
    static let mix = Playlist(id: "applemusic:playlist:p.1", name: "Mix", tracks: [b1, a1], coverID: small("m"),
                              largeCoverID: large("m"))
    static let unread = Playlist(id: "applemusic:playlist:p.2", name: "Later", tracks: [], trackCount: 40,
                                 coverID: small("b"), coverFromSong: true)
    static let lists = [albums, all, mix, unread]
    static let read: Set<String> = [albums.id, all.id, mix.id]

    // MARK: - The model

    @Test func theListsComeBackAsTheyWere() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theListsComeBackAsTheyWere") }

        let saved = SavedLists.build(Self.lists, read: Self.read)
        let back = saved.restored()
        #expect(back.lists == Self.lists)
        #expect(back.read == Self.read)
        #expect(back.lists.map(\.trackCount) == [3, 4, 2, 40])
        #expect(back.lists[3].coverFromSong)
        #expect(back.lists[0].tracks[0].artists == [ArtistRef(id: "r1", name: "R")])
        #expect(back.lists[0].tracks[0].disc == 1)
    }

    @Test func eachSongCoverAndAlbumIsKeptOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) eachSongCoverAndAlbumIsKeptOnce") }

        let saved = SavedLists.build(Self.lists, read: Self.read)
        #expect(saved.songCount == 4)  // a1, a2, b1, c1
        #expect(saved.covers.count == 4)  // a and b, small and large (a list keeps its own cover inline)
        #expect(saved.albums.count == 2)
        #expect(saved.artists.count == 1)
        #expect(saved.listCount == 4)
        #expect(saved.readCount == 3)
    }

    @Test func theStateOfOneReadIsNotKept() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theStateOfOneReadIsNotKept") }

        var gone = Self.a1; gone.missing = true
        let unknown = Track(id: "u", title: "u", artist: "x", duration: 1, coverUnknown: true)
        let p = Playlist(id: "applemusic:playlist:p.3", name: "P", tracks: [gone, unknown])
        let back = SavedLists.build([p], read: [p.id]).restored().lists[0].tracks
        #expect(back.map(\.missing) == [false, false])
        #expect(back.map(\.coverUnknown) == [false, false])
        #expect(back.map(\.id) == ["a1", "u"])
    }

    /// CTO point 1: a list whose newest answer came with catalog parts skipped (no network) is
    /// never written from that answer: the file keeps its older entry.
    @Test func aReadWithNoNetworkKeepsTheOldEntry() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aReadWithNoNetworkKeepsTheOldEntry") }

        let old = SavedLists.build(Self.lists, read: Self.read)
        var offline = Self.mix; offline.tracks = [Self.b1]  // the catalog song was skipped
        let lists = [Self.albums, Self.all, offline, Self.unread]
        let kept = SavedLists.build(lists, read: Self.read, fullRead: { $0 != offline.id }, old: old)
        #expect(kept.tracks(of: offline.id) == Self.mix.tracks)
        // With no old entry, the list is kept with no songs.
        let none = SavedLists.build(lists, read: Self.read, fullRead: { $0 != offline.id })
        #expect(none.tracks(of: offline.id) == nil)
        #expect(none.restored().read == [Self.albums.id, Self.all.id])
        // The next answer with the network writes the new songs.
        let online = SavedLists.build(lists, read: Self.read, old: kept)
        #expect(online.tracks(of: offline.id) == [Self.b1])
    }

    /// A list that no read answered in this launch (it came from the file) keeps its old songs:
    /// the file is never written from file data.
    @Test func aListNotReadInThisLaunchKeepsItsOldSongs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aListNotReadInThisLaunchKeepsItsOldSongs") }

        let old = SavedLists.build(Self.lists, read: Self.read)
        var renamed = Self.mix; renamed.name = "Mix 2"; renamed.tracks = []  // the playlist list read again only
        let next = SavedLists.build([Self.albums, renamed], read: [Self.albums.id], old: old)
        #expect(next.tracks(of: renamed.id) == Self.mix.tracks)
        #expect(next.restored().lists[1].name == "Mix 2")
        // A list that left the store leaves the file.
        #expect(next.tracks(of: Self.all.id) == nil)
        #expect(next.listCount == 2)
    }

    @Test func pastTheCapTheListsReadMostRecentlyStayWhole() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) pastTheCapTheListsReadMostRecentlyStayWhole") }

        let newest = [Self.albums.id: 10.0, Self.all.id: 30.0, Self.mix.id: 20.0]
        let saved = SavedLists.build(Self.lists, read: Self.read, newest: newest, cap: 4)
        #expect(saved.tracks(of: Self.all.id) == Self.all.tracks)  // newest, 4 songs
        #expect(saved.tracks(of: Self.mix.id) == Self.mix.tracks)  // its songs are in All already
        #expect(saved.tracks(of: Self.albums.id) == Self.albums.tracks)
        let tight = SavedLists.build(Self.lists, read: Self.read, newest: newest, cap: 3)
        #expect(tight.tracks(of: Self.all.id) == nil)  // does not fit whole
        #expect(tight.tracks(of: Self.mix.id) == Self.mix.tracks)
        #expect(tight.tracks(of: Self.albums.id) == Self.albums.tracks)
        #expect(tight.songCount == 3)
        #expect(tight.listCount == 4)  // the names and counts stay
    }

    @Test func noListsIsEmpty() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noListsIsEmpty") }

        #expect(SavedLists.build([], read: []).isEmpty)
        #expect(SavedLists().restored() == SavedLists.Restored(lists: [], read: []))
    }

    // MARK: - When it is written

    static let saved = SavedLists.build(lists, read: read)

    @Test func nothingIsWrittenBeforeTheLaunchReadEnds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) nothingIsWrittenBeforeTheLaunchReadEnds") }

        var writes = SavedListWrites()
        #expect(writes.step(signedIn: true, readAt: ["x": 1], now: 1000) { Self.saved } == .none)
        #expect(writes.step(signedIn: true, readAt: ["x": 1], now: 1000, leaving: true) { Self.saved } == .none)
        writes.launchRead(nil)
        #expect(writes.step(signedIn: true, readAt: ["x": 1], now: 1001) { Self.saved } == .write(Self.saved))
    }

    @Test func onlyAfterAReadAndOnlyWhenTheListsChanged() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) onlyAfterAReadAndOnlyWhenTheListsChanged") }

        var writes = SavedListWrites()
        writes.launchRead(Self.saved)  // the file has these lists
        var built = 0
        #expect(writes.step(signedIn: true, readAt: ["x": 1], now: 1000) { built += 1; return Self.saved } == .none)
        #expect(writes.step(signedIn: true, readAt: ["x": 1], now: 2000) { built += 1; return Self.saved } == .none)
        #expect(built == 1)  // no new read: not built again
        let changed = SavedLists.build([Self.albums], read: [Self.albums.id])
        #expect(writes.step(signedIn: true, readAt: ["x": 1], now: 3000) { changed } == .none)  // no read answered
        #expect(writes.step(signedIn: true, readAt: ["x": 2], now: 3000) { changed } == .write(changed))
    }

    /// Codex on #1069: right after the launch read, with no read answered, an empty store does
    /// not replace the file. A read that answered before the launch read still writes.
    @Test func noReadAnsweredKeepsTheFile() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noReadAnsweredKeepsTheFile") }

        var writes = SavedListWrites()
        writes.launchRead(Self.saved)
        #expect(writes.step(signedIn: true, readAt: [:], now: 1000) { SavedLists() } == .none)
        #expect(writes.step(signedIn: true, readAt: [:], now: 2000, leaving: true) { SavedLists() } == .none)
        let first = SavedLists.build([Self.albums], read: [Self.albums.id])
        #expect(writes.step(signedIn: true, readAt: [Self.albums.id: 1500], now: 2001) { first } == .write(first))
    }

    @Test func aChangeWaitsAMinuteOrTheAppLeavingTheFront() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aChangeWaitsAMinuteOrTheAppLeavingTheFront") }

        var writes = SavedListWrites()
        writes.launchRead(nil)
        #expect(writes.step(signedIn: true, readAt: ["x": 1], now: 1000) { Self.saved } == .write(Self.saved))
        let next = SavedLists.build([Self.albums], read: [Self.albums.id])
        #expect(writes.step(signedIn: true, readAt: ["x": 2], now: 1010) { next } == .none)
        #expect(writes.step(signedIn: true, readAt: ["x": 2], now: 1059) { next } == .none)
        #expect(writes.step(signedIn: true, readAt: ["x": 2], now: 1060) { next } == .write(next))
        let third = SavedLists.build([Self.all], read: [Self.all.id])
        #expect(writes.step(signedIn: true, readAt: ["x": 3], now: 1070, leaving: true) { third } == .write(third))
    }

    @Test func emptyListsReplaceAFileButNeverNoFile() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) emptyListsReplaceAFileButNeverNoFile") }

        var writes = SavedListWrites()
        writes.launchRead(nil)
        #expect(writes.step(signedIn: true, readAt: ["x": 1], now: 1000) { SavedLists() } == .none)
        var kept = SavedListWrites()
        kept.launchRead(Self.saved)
        #expect(kept.step(signedIn: true, readAt: ["x": 1], now: 1000) { SavedLists() } == .write(SavedLists()))
    }

    @Test func aSignOutRemovesTheFileButTheLaunchLoginCheckDoesNot() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSignOutRemovesTheFileButTheLaunchLoginCheckDoesNot") }

        var writes = SavedListWrites()
        writes.launchRead(nil)
        #expect(writes.step(signedIn: false, readAt: [:], now: 1000) { Self.saved } == .none)
        #expect(writes.step(signedIn: true, readAt: ["x": 1], now: 1000) { Self.saved } == .write(Self.saved))
        #expect(writes.step(signedIn: false, readAt: [:], now: 1001) { Self.saved } == .remove(.signOut))
        #expect(writes.step(signedIn: false, readAt: [:], now: 1002) { Self.saved } == .none)
        // Signed in again: the lists are written again (nothing is taken as written).
        #expect(writes.step(signedIn: true, readAt: ["x": 1], now: 1003) { Self.saved } == .write(Self.saved))
    }

    /// CTO on #1069: a launch whose login check ends signed out removes the file once, so no
    /// other account's lists stay on the phone. While the check runs, the file stays.
    @Test func aLaunchThatEndsSignedOutRemovesTheFileOnce() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aLaunchThatEndsSignedOutRemovesTheFileOnce") }

        var writes = SavedListWrites()
        writes.launchRead(Self.saved)
        #expect(writes.step(signedIn: false, readAt: [:], now: 1000) { Self.saved } == .none)  // the check runs
        #expect(writes.step(signedIn: false, readAt: [:], now: 1001, loginChecked: true) { Self.saved } == .remove(.signOut))
        #expect(writes.step(signedIn: false, readAt: [:], now: 1002, loginChecked: true) { Self.saved } == .none)
        // Signed in later: the new lists are written (the old ones are not taken as written).
        #expect(writes.step(signedIn: true, readAt: ["x": 1], now: 1003, loginChecked: true) { Self.saved } == .write(Self.saved))
    }

    /// CTO on #1069: `fits` counts the new songs by their fields, with no copy of the builder.
    @Test func fitsCountsOnlyNewSongs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) fitsCountsOnlyNewSongs") }

        var b = SavedLists.Builder()
        for t in [Self.a1, Self.a2] { _ = b.add(t) }
        var gone = Self.a1; gone.missing = true  // the same song as the file keeps it
        #expect(b.fits([Self.a1, gone, Self.a2, Self.b1], cap: 3))  // one new song
        #expect(b.fits([Self.b1, Self.b1], cap: 3))  // twice is one
        #expect(!b.fits([Self.b1, Self.c1], cap: 3))
        #expect(b.value.songs.count == 2)  // nothing added
        var other = Self.a1; other.title = "another title"
        #expect(!b.fits([Self.b1, other], cap: 3))  // other fields: another song
    }

    @Test func aNewAccountRemovesTheFileAndTheNextReadWritesTheNewLists() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aNewAccountRemovesTheFileAndTheNextReadWritesTheNewLists") }

        var writes = SavedListWrites()
        writes.launchRead(Self.saved)
        #expect(writes.newAccount() == .remove(.newAccount))
        let theirs = SavedLists.build([Self.albums], read: [Self.albums.id])
        #expect(writes.step(signedIn: true, readAt: ["x": 1], now: 1000) { theirs } == .write(theirs))
        // The old lists are not taken as written any more.
        var back = SavedListWrites()
        back.launchRead(Self.saved)
        _ = back.newAccount()
        #expect(back.step(signedIn: true, readAt: ["x": 1], now: 1000) { Self.saved } == .write(Self.saved))
    }

    // MARK: - The file

    func file() throws -> SavedListsFile {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("lists-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return SavedListsFile(url: folder.appendingPathComponent(SavedListsFile.name))
    }

    /// Off since 19:38 JST 12-19: a file left by builds 142-143 is removed at launch, unread.
    @Test func aLeftOverFileIsRemoved() async throws {
        let disk = try file()
        #expect(await disk.removeLeftOver() == nil)  // none: no line
        _ = await disk.write(Self.saved)
        let line = try #require(await disk.removeLeftOver())
        #expect(line.hasPrefix("saved lists file: removed, saved lists off"))
        #expect(!FileManager.default.fileExists(atPath: disk.url.path))
    }

    @Test func noFileIsNoLists() async throws {
        let read = try await file().read()
        #expect(read.lists == nil)
        #expect(read.line == "saved lists file: none")
    }

    @Test func aFileThatDoesNotDecodeIsAsAbsent() async throws {
        let disk = try file()
        try Data("not json".utf8).write(to: disk.url)
        let read = await disk.read()
        #expect(read.lists == nil)
        #expect(read.line == "saved lists file: did not decode, 1 KB")
        // Parts that do not fit together count the same.
        let song = #"{"i":"s","t":"t","a":"a","d":1"#
        for bad in [
            #"{"v":2,"covers":[],"albums":[],"artists":[],"songs":[],"lists":[]}"#,
            #"{"v":1,"covers":[],"albums":[],"artists":[],"songs":[\#(song),"c":0}],"lists":[]}"#,
            #"{"v":1,"covers":[],"albums":[],"artists":[],"songs":[\#(song),"b":0}],"lists":[]}"#,
            #"{"v":1,"covers":[],"albums":[],"artists":[],"songs":[\#(song),"r":[0]}],"lists":[]}"#,
            #"{"v":1,"covers":[],"albums":[],"artists":[],"songs":[\#(song)}],"lists":[{"i":"l","n":"","k":0,"s":[1]}]}"#,
            #"{"v":1,"covers":[],"albums":[],"artists":[],"songs":[],"lists":[{"i":"l","n":"","k":0},{"i":"l","n":"","k":0}]}"#,
        ] {
            try Data(bad.utf8).write(to: disk.url)
            #expect(await disk.read().lists == nil)
        }
        // The same shape with the parts in range reads.
        let good = #"{"v":1,"covers":[],"albums":[],"artists":[],"songs":[\#(song)}],"lists":[{"i":"l","n":"","k":1,"s":[0]}]}"#
        try Data(good.utf8).write(to: disk.url)
        #expect(await disk.read().lists?.songCount == 1)
    }

    @Test func theFileKeepsTheListsAndIsRemoved() async throws {
        let disk = try file()
        let wrote = await disk.write(Self.saved)
        #expect(wrote.hasPrefix("saved lists file: wrote 3 of 4 lists, 4 songs, 4 covers, ") && wrote.hasSuffix(" ms"))
        let read = await disk.read()
        #expect(read.lists == Self.saved)
        #expect(read.line.hasPrefix("saved lists file: read 3 of 4 lists, 4 songs, 4 covers, ") && read.line.contains(" KB, "))
        #expect(try String(decoding: Data(contentsOf: disk.url), as: UTF8.self).contains(#""https://is1-ssl"#))
        #expect(await disk.remove(.signOut) == "saved lists file: removed at sign-out")
        #expect(await disk.read().lists == nil)
        _ = await disk.write(Self.saved)
        #expect(await disk.remove(.newAccount) == "saved lists file: removed, new account")
        #expect(await disk.read().lists == nil)
    }

    /// The play log lines carry counts only: no list or song names.
    @Test func theLogLinesCarryNoNames() async throws {
        let disk = try file()
        let lines = [await disk.read().line, await disk.write(Self.saved), await disk.read().line,
                     await disk.remove(.signOut), await disk.remove(.newAccount)]
        for line in lines {
            #expect(!PlayLog.carriesNames(line))
            for name in ["Mix", "Albums", "Later", "t a1", "a1", "applemusic"] { #expect(!line.contains(name)) }
        }
    }

    // MARK: - The size (plan: ~0.35 MB for 775 songs, ~6 MB for 20,000)

    /// A library like Jason's (775 songs) and a full one (20,000 songs on 2,000 albums, 10
    /// playlists), with real-length addresses and IDs. Prints the size and times on the CI
    /// machine; the phone logs its own (`saved lists file:` lines).
    func library(songs: Int, albums: Int, playlists: Int) -> [Playlist] {
        let covers = (0..<albums).map { "1\($0 % 9)6/v4/ab/cd/ef/\(UUID().uuidString.lowercased())/\(196_589 + $0).jpg" }
        let albumList = (0..<albums).map { Album(id: "l.\(UUID().uuidString.prefix(8))", name: "Album name \($0)",
                                                 artist: "Album Artist \($0 % 300)") }
        let tracks = (0..<songs).map { i -> Track in
            let a = i * albums / songs
            return Track(id: "i.\(UUID().uuidString.prefix(14))", title: "A song title of some length \(i)",
                         artist: "Artist Name \(a % 300)", duration: 201.5 + Double(i % 90), coverID: Self.small(covers[a]),
                         album: albumList[a], disc: 1, number: i % 12 + 1, largeCoverID: Self.large(covers[a]))
        }
        var lists = [Playlist(id: Playlist.libraryID, name: "Albums", tracks: tracks),
                     Playlist(id: Playlist.allSongsID, name: "All", tracks: tracks.reversed())]
        for p in 0..<playlists {
            lists.append(Playlist(id: "p.\(UUID().uuidString.prefix(14))", name: "Playlist \(p)",
                                  tracks: Array(tracks.shuffled().prefix(min(songs, 1000))),
                                  coverID: Self.small(covers[p % albums]), largeCoverID: Self.large(covers[p % albums])))
        }
        return lists
    }

    @Test(arguments: [(775, 60, 9, 500_000), (20_000, 2_000, 10, 8_000_000)])
    func theSize(songs: Int, albums: Int, playlists: Int, limit: Int) async throws {
        let lists = library(songs: songs, albums: albums, playlists: playlists)
        let started = ContinuousClock.now
        let saved = SavedLists.build(lists, read: Set(lists.map(\.id)))
        let buildMs = PlayLog.ms(since: started)
        #expect(saved.songCount == songs)
        let disk = try file()
        let wrote = await disk.write(saved)
        let read = await disk.read()
        #expect(read.lists == saved)
        let restoredAt = ContinuousClock.now
        let back = try #require(read.lists).restored()
        let restoreMs = PlayLog.ms(since: restoredAt)
        #expect(back.lists == lists)
        let bytes = try Data(contentsOf: disk.url).count
        // CTO: the cost of one `fits` near the cap (a key lookup per song, no copy).
        var b = SavedLists.Builder()
        for t in lists[0].tracks.dropLast() { _ = b.add(t) }
        let fitsAt = ContinuousClock.now
        let fits = b.fits(lists[1].tracks, cap: songs)
        let fitsMs = PlayLog.ms(since: fitsAt)
        #expect(fits)
        print("saved lists measure \(songs): fits near the cap \(fitsMs) ms")
        print("saved lists measure \(songs): build \(buildMs) ms; \(wrote); \(read.line); restore \(restoreMs) ms; file \(bytes) bytes")
        #expect(bytes < limit)
    }
}
