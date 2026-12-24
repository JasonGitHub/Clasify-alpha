import Foundation
import Testing
@testable import ClasifyCore

/// CLA-367 PR 3 (Jason 19:34 JST 12-17): the iPhone remembers its songs' cover IDs between
/// launches (`CoverIDTable`, `CoverIDFile`). After a restart with no network, a list read has no
/// catalog cover IDs, but the covers known before the restart still show.
@Suite struct RememberedCoverIDTests {
    static func small(_ c: String) -> String { "https://is1-ssl.mzstatic.com/image/thumb/Music/\(c)/300x300bb.jpg" }
    static func large(_ c: String) -> String { "https://is1-ssl.mzstatic.com/image/thumb/Music/\(c)/640x640bb.jpg" }
    static let album = Album(id: "applemusic:album:a", name: "A", artist: "x")
    static let other = Album(id: "applemusic:album:b", name: "B", artist: "y")
    static func song(_ id: String, _ c: String?, _ album: Album = album, _ n: Int = 1) -> Track {
        Track(id: id, title: id, artist: "x", duration: 100, coverID: c.map(small), album: album, number: n,
              largeCoverID: c.map(large))
    }
    static let songs = [song("a1", "a", album, 1), song("a2", "a", album, 2), song("b1", "b", other, 1)]
    /// The same songs, read with no network: no cover IDs, and the read could not say.
    static let offline = songs.map { var t = $0; t.coverID = nil; t.largeCoverID = nil; t.coverUnknown = true; return t }
    static let covers = [album.id: small("a"), other.id: small("b")]

    /// Albums open, with the library read `tracks` (token 1).
    func albums(_ tracks: [Track], remembered: CoverIDTable? = nil) -> AppState {
        var s = mainMenu()
        send(&s, .libraryWords(.appleMusic))
        if let remembered { send(&s, .coverIDsRemembered(remembered)) }
        send(&s, .wheel(3), .select, .tracksLoaded(token: 1, playlist: Playlist.libraryID, tracks: tracks))
        return s
    }

    /// A folder of its own for one test's file.
    func file() throws -> CoverIDFile {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("coverIDs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return CoverIDFile(url: folder.appendingPathComponent(CoverIDFile.name))
    }

    // MARK: - The restart

    @Test func aRestartWithNoNetworkKeepsTheCoversKnownBefore() async throws {
        let before = albums(Self.songs)
        #expect(before.albumCovers == Self.covers)
        let disk = try file()
        _ = await disk.write(before.coverIDsToRemember())
        // A new launch: the file comes in, then the library is read with no network.
        let table = try #require(await disk.read().table)
        let after = albums(Self.offline, remembered: table)
        #expect(after.albumCovers == Self.covers)
        #expect(after.albumLargeCovers == [Self.album.id: Self.large("a"), Self.other.id: Self.large("b")])
        #expect(after.coverFlowAlbums.count == 2)
    }

    @Test func theRememberedIDsFillAReadThatCameFirst() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theRememberedIDsFillAReadThatCameFirst") }

        var s = albums(Self.offline)
        #expect(s.albumCovers.isEmpty)
        send(&s, .coverIDsRemembered(albums(Self.songs).coverIDsToRemember()))
        #expect(s.albumCovers == Self.covers)
        #expect(s.tracks(in: Playlist.libraryID).allSatisfy { !$0.coverUnknown })
    }

    @Test func aCoverIDThatAReadFoundWins() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aCoverIDThatAReadFoundWins") }

        let old = albums(Self.songs).coverIDsToRemember()
        var newer = Self.songs
        newer[2].coverID = Self.small("b2")
        var s = albums(newer, remembered: old)
        #expect(s.albumCovers[Self.other.id] == Self.small("b2"))
        send(&s, .coverIDsRemembered(old))  // late: still the read's
        #expect(s.albumCovers[Self.other.id] == Self.small("b2"))
    }

    @Test func aReadThatAnswersNoCoverClearsTheRememberedOne() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aReadThatAnswersNoCoverClearsTheRememberedOne") }

        let old = albums(Self.songs).coverIDsToRemember()
        var answered = Self.offline
        answered[2].coverUnknown = false  // the catalog answered: b1 has no cover
        let s = albums(answered, remembered: old)
        #expect(s.albumCovers == [Self.album.id: Self.small("a")])
        let table = s.coverIDsToRemember()
        #expect(table.songs == ["a1", "a2"])  // b1 left the table
    }

    @Test func aSignOutForgetsTheRememberedIDs() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSignOutForgetsTheRememberedIDs") }

        var s = albums(Self.offline, remembered: albums(Self.songs).coverIDsToRemember())
        #expect(!s.rememberedCoverIDs.table.isEmpty)
        send(&s, .expire)
        #expect(s.rememberedCoverIDs.table.isEmpty)
    }

    // MARK: - The table

    @Test func theTableNamesEachCoverOnceAndOnlyCoversOnDisk() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theTableNamesEachCoverOnceAndOnlyCoversOnDisk") }

        var songs = Self.songs
        songs.append(Track(id: "s1", title: "s", artist: "x", duration: 1, coverID: String(repeating: "ab", count: 20)))
        let table = albums(songs).coverIDsToRemember()
        #expect(table.songs == ["a1", "a2", "b1"])
        #expect(table.coverCount == 2)
        #expect(table.small == [Self.small("a"), Self.small("b")])
        #expect(table.large == [Self.large("a"), Self.large("b")])
    }

    /// CTO: past the cap the songs of the lists read most recently stay.
    @Test func pastTheCapTheListsReadMostRecentlyStay() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) pastTheCapTheListsReadMostRecentlyStay") }

        var s = mainMenu()
        let older = Playlist(id: "applemusic:playlist:old", name: "Old", tracks: (0..<3).map { Self.song("o\($0)", "o\($0)") })
        let newer = Playlist(id: "applemusic:playlist:new", name: "New", tracks: (0..<3).map { Self.song("n\($0)", "n\($0)") })
        s.library = [older, newer]
        s.loadedTracks = [older.id, newer.id]
        s.readAt = [older.id: 100, newer.id: 200]
        #expect(s.coverIDsToRemember(cap: 4).songs == ["n0", "n1", "n2", "o0"])
        s.readAt[older.id] = 300
        #expect(s.coverIDsToRemember(cap: 4).songs == ["o0", "o1", "o2", "n0"])
        // The remembered songs that no read named come last.
        s.rememberedCoverIDs = RememberedCoverIDs(albums(Self.songs).coverIDsToRemember())
        #expect(s.coverIDsToRemember().songs == ["o0", "o1", "o2", "n0", "n1", "n2", "a1", "a2", "b1"])
        #expect(s.coverIDsToRemember(cap: 7).songs.last == "a1")
    }

    @Test func aSongWhoseCoverIsUnknownKeepsItsRememberedEntry() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSongWhoseCoverIsUnknownKeepsItsRememberedEntry") }

        var s = mainMenu()
        s.rememberedCoverIDs = RememberedCoverIDs(albums(Self.songs).coverIDsToRemember())
        s.library = [Playlist(id: "applemusic:playlist:p", name: "P", tracks: [Self.offline[2]])]
        s.loadedTracks = ["applemusic:playlist:p"]
        #expect(s.coverIDsToRemember().songs == ["a1", "a2", "b1"])
    }

    @Test func theCoverUnknownMarkIsNoChangeOfASong() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) theCoverUnknownMarkIsNoChangeOfASong") }

        var t = Self.songs[0]
        t.coverID = nil
        var u = t
        u.coverUnknown = true
        #expect(t == u)
        #expect(!Track(id: "x", title: "", artist: "", duration: 0, coverID: "c", coverUnknown: true).coverUnknown)
    }

    // MARK: - When it is written

    @Test func twoReadsWithTheSameAnswerWriteOnceAndMakeNothingStale() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) twoReadsWithTheSameAnswerWriteOnceAndMakeNothingStale") }

        var s = albums(Self.songs)
        s.library.append(Playlist(id: Playlist.allSongsID, name: "", tracks: Self.songs))
        s.loadedTracks.insert(Playlist.allSongsID); s.readAt[Playlist.allSongsID] = 100
        var writes = CoverIDWrites()
        writes.launchRead(nil)  // no file at launch
        let first = writes.step(s, now: 1000)
        #expect(first == .write(s.coverIDsToRemember()))
        s.refreshing = [Playlist.libraryID]
        send(&s, .tracksRefreshed(playlist: Playlist.libraryID, tracks: Self.songs), now: 2000)
        #expect(s.readAt[Playlist.libraryID] == 2000)  // the read answered
        #expect(s.readAt[Playlist.allSongsID] == 100)  // nothing stale
        #expect(writes.step(s, now: 2000) == .none)  // the same table: no write
        // Offline: the same songs with no cover IDs keep theirs: still no write, nothing stale.
        s.refreshing = [Playlist.libraryID]
        send(&s, .tracksRefreshed(playlist: Playlist.libraryID, tracks: Self.offline), now: 3000)
        #expect(s.readAt[Playlist.allSongsID] == 100)
        #expect(writes.step(s, now: 3000) == .none)
    }

    @Test func aChangedTableWaitsAMinuteOrTheAppLeavingTheFront() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aChangedTableWaitsAMinuteOrTheAppLeavingTheFront") }

        var s = albums(Self.songs)
        var writes = CoverIDWrites()
        writes.launchRead(nil)  // no file at launch
        #expect(writes.step(s, now: 1000) != .none)
        s.library[0].tracks[2].coverID = Self.small("b2"); s.readAt[Playlist.libraryID] = 1010
        #expect(writes.step(s, now: 1010) == .none)  // within the minute
        #expect(writes.step(s, now: 1030) == .none)
        #expect(writes.step(s, now: 1060) == .write(s.coverIDsToRemember()))
        #expect(writes.step(s, now: 1200) == .none)  // nothing new
        s.library[0].tracks[2].coverID = Self.small("b3"); s.readAt[Playlist.libraryID] = 1210
        #expect(writes.step(s, now: 1210, leaving: true) == .write(s.coverIDsToRemember()))
    }

    @Test func noReadNoWrite() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) noReadNoWrite") }

        var s = albums(Self.songs)
        var writes = CoverIDWrites()
        writes.launchRead(s.coverIDsToRemember())  // the file has this table
        #expect(writes.step(s, now: 1000) == .none)
        s.library[0].tracks[2].coverID = Self.small("b2")  // no read answered (`readAt` the same)
        #expect(writes.step(s, now: 2000) == .none)
    }

    @Test func aSignOutRemovesTheFileButTheLaunchLoginCheckDoesNot() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) aSignOutRemovesTheFileButTheLaunchLoginCheckDoesNot") }

        var s = albums(Self.songs)
        var writes = CoverIDWrites()
        writes.launchRead(nil)  // no file at launch
        s.signedIn = false  // before the stored login comes back
        #expect(writes.step(s, now: 1000) == .none)
        #expect(!writes.signedOutSinceStart)
        s.signedIn = true
        #expect(writes.step(s, now: 1000) != .none)
        send(&s, .expire)
        #expect(writes.step(s, now: 1001) == .remove)
        #expect(writes.signedOutSinceStart)
        #expect(writes.step(s, now: 1002) == .none)
    }

    // MARK: - The file

    @Test func noFileIsNoTable() async throws {
        let disk = try file()
        let read = await disk.read()
        #expect(read.table == nil)
        #expect(read.line == "cover IDs file: none")
    }

    @Test func aFileThatDoesNotDecodeIsAsAbsent() async throws {
        let disk = try file()
        try Data("not json".utf8).write(to: disk.url)
        let read = await disk.read()
        #expect(read.table == nil)
        #expect(read.line == "cover IDs file: did not decode, 1 KB")
        // Parts that do not fit together count the same.
        try Data(#"{"v":1,"small":["a"],"large":[null],"songs":["s"],"cover":[3]}"#.utf8).write(to: disk.url)
        #expect(await disk.read().table == nil)
        try Data(#"{"v":2,"small":[],"large":[],"songs":[],"cover":[]}"#.utf8).write(to: disk.url)
        #expect(await disk.read().table == nil)
    }

    @Test func theFileKeepsTheTableAndASignOutRemovesIt() async throws {
        let disk = try file()
        let table = albums(Self.songs).coverIDsToRemember()
        let wrote = await disk.write(table)
        #expect(wrote.hasPrefix("cover IDs file: wrote 3 songs, 2 covers, 1 KB, "))
        let read = await disk.read()
        #expect(read.table == table)
        #expect(read.line.hasPrefix("cover IDs file: read 3 songs, 2 covers, 1 KB, "))
        #expect(await disk.remove() == "cover IDs file: removed at sign-out")
        #expect(await disk.read().table == nil)
    }

    /// CTO: the measured size and times for a full table (20,000 songs on 2,000 albums), on
    /// the CI machine. The play log gives the iPhone's own (`cover IDs file:` lines).
    @Test func aFullTableMeasure() async throws {
        // Apple's real addresses look like ".../Music126/v4/ab/cd/ef/<uuid>/196589.jpg/300x300bb.jpg".
        let albums = (0..<CoverIDTable.cap / 10).map { "1\($0 % 9)6/v4/ab/cd/ef/\(UUID().uuidString.lowercased())/\(196_589 + $0).jpg" }
        var b = CoverIDTable.Builder()
        for i in 0..<CoverIDTable.cap {
            _ = b.add("i.\(UUID().uuidString.prefix(14))", small: Self.small(albums[i / 10]), large: Self.large(albums[i / 10]))
        }
        #expect(b.table.coverCount == CoverIDTable.cap / 10)
        let table = b.table
        #expect(table.songCount == CoverIDTable.cap)
        let disk = try file()
        let wrote = await disk.write(table)
        let read = await disk.read()
        #expect(read.table == table)
        let bytes = try Data(contentsOf: disk.url).count
        let started = ContinuousClock.now
        let memory = RememberedCoverIDs(read.table ?? table)
        let indexMs = PlayLog.ms(since: started)
        // Memory: each address once (shared Strings), each song ID once, two Ints per song.
        let smallBytes: Int = table.small.reduce(0) { $0 + $1.utf8.count }
        let largeBytes: Int = table.large.reduce(0) { $0 + ($1?.utf8.count ?? 0) }
        let songBytes: Int = table.songs.reduce(0) { $0 + $1.utf8.count }
        let headers: Int = 16 * (table.small.count * 2 + table.songs.count) + 8 * table.songs.count
        let estimate: Int = smallBytes + largeBytes + songBytes + headers + 48 * memory.place.count
        print("CLA-367 measure: \(wrote); \(read.line); index \(indexMs) ms; file \(bytes) bytes; memory ~\(estimate / 1000) KB")
        #expect(bytes < 2_000_000)
    }

    // MARK: - Codex on #988: an empty table, and the launch read

    /// The same songs, read with the network: the catalog answered "no cover" for each.
    static let answeredNone = songs.map { var t = $0; t.coverID = nil; t.largeCoverID = nil; return t }

    @Test func anEmptyTableReplacesAFileWhenEveryRememberedSongLostItsCover() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anEmptyTableReplacesAFileWhenEveryRememberedSongLostItsCover") }

        let old = albums(Self.songs).coverIDsToRemember()
        let s = albums(Self.answeredNone, remembered: old)
        #expect(s.coverIDsToRemember().isEmpty)
        var writes = CoverIDWrites()
        writes.launchRead(old)
        #expect(writes.step(s, now: 1000) == .write(CoverIDTable()))
        #expect(writes.step(s, now: 2000) == .none)  // written once
    }

    @Test func anEmptyTableNeverReplacesNoFile() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) anEmptyTableNeverReplacesNoFile") }

        let s = albums(Self.answeredNone)
        var writes = CoverIDWrites()
        writes.launchRead(nil)
        #expect(writes.step(s, now: 1000) == .none)
    }

    /// A read that answers before the file comes in: no write until the launch read ended, then
    /// the table is built again with the remembered songs, so the file keeps them.
    @Test func nothingIsWrittenBeforeTheLaunchReadEnds() {
        let cpu0 = threadCPU(); defer { print("TEST-CPU \(String(format: "%.3f", threadCPU() - cpu0)) nothingIsWrittenBeforeTheLaunchReadEnds") }

        let old = albums(Self.songs).coverIDsToRemember()
        var s = albums([Self.song("c1", "c")])  // a read came first
        var writes = CoverIDWrites()
        #expect(writes.step(s, now: 1000) == .none)
        #expect(writes.step(s, now: 2000, leaving: true) == .none)
        writes.launchRead(old)
        send(&s, .coverIDsRemembered(old))
        #expect(writes.step(s, now: 2001) == .write(s.coverIDsToRemember()))
        #expect(s.coverIDsToRemember().songs == ["c1", "a1", "a2", "b1"])
    }
}
