import Foundation
import Testing
@testable import ClasifyCore

/// Jason 16:40 JST 12-18 (build 128): offline, the main menu showed the notes mark although two
/// songs were downloaded. The phone asks the large cover there, and it was never on disk. While
/// online, the phone now keeps the large cover of the downloaded music on disk.
@MainActor
struct OfflineCoversTests {
    static func cover(_ name: String, _ side: Int) -> String {
        "https://is1-ssl.mzstatic.com/image/thumb/Music/\(name)/\(side)x\(side)bb.jpg"
    }

    static func song(_ id: String, album: String) -> Track {
        Track(id: id, title: id, artist: "a", duration: 100, coverID: cover(album, 300),
              album: Album(id: "applemusic:album:\(album)", name: album), largeCoverID: cover(album, 640))
    }

    /// The phone on Apple Music: library songs a1, a2 (album A), b1 (album B), c1 (album C), and
    /// the playlist Road (its own cover; r1 of album R, and b1). Downloaded: b1 and r1.
    func phone(downloaded: DownloadedSet? = DownloadedSet(songs: ["b1", "r1"], playlists: ["road"])) -> AppState {
        var s = mainMenu()
        s.platform = .phone
        s.words = .appleMusic
        let songs = [Self.song("a1", album: "A"), Self.song("a2", album: "A"), Self.song("b1", album: "B"), Self.song("c1", album: "C")]
        s.library = [Playlist(id: Playlist.libraryID, name: "Library", tracks: songs),
                     Playlist(id: "road", name: "Road", tracks: [Self.song("r1", album: "R"), Self.song("b1", album: "B")],
                              coverID: Self.cover("Road", 300), largeCoverID: Self.cover("Road", 640))]
        s.loadedTracks = [Playlist.libraryID, "road"]
        if let downloaded { send(&s, .downloadedRead(downloaded)) }
        return s
    }

    /// A store in memory that counts the fetches running at once.
    actor FakeStore: CoverStore {
        var saved: [String: Data] = [:]
        init(_ saved: [String: Data] = [:]) { self.saved = saved }
        func data(for coverID: String) async -> Data? { saved[coverID] }
        func store(_ data: Data, for coverID: String) async { saved[coverID] = data }
    }

    actor Network {
        var asked: [String] = []
        var now = 0, most = 0
        let failing: Set<String>
        init(failing: Set<String> = []) { self.failing = failing }
        func fetch(_ id: String) async -> Data? {
            asked.append(id)
            now += 1; most = max(most, now)
            await Task.yield()
            now -= 1
            return failing.contains(id) ? nil : Data(("image " + id).utf8)
        }
    }

    /// The red test of the fault: online, after a downloaded read, the large covers that the
    /// main menu asks offline are on disk. Then the offline main menu finds each one there.
    @Test func theDownloadedMusicsLargeCoversGoToDiskWhileOnline() async {
        let s = phone()
        let disk = FakeStore()
        let net = Network()
        let art = s.downloadedArt
        let kept = await OfflineCovers.keep(art.ids, disk: disk, fetch: { await net.fetch($0) }, valid: { !$0.isEmpty })
        // Offline: the pool is the downloaded albums B and R (and the Road playlist); each cover
        // the main menu asks there is on disk.
        var offline = s
        send(&offline, .networkPath(satisfied: false), now: 10)
        send(&offline, .tick, now: 10 + AppState.offlineWait)
        #expect(offline.downloadedOnly)
        let asked = offline.artPool.compactMap { OfflineCovers.mainArtID($0, smallStandsIn: false) }
        #expect(!asked.isEmpty)
        for id in asked { #expect(await disk.saved[id] != nil, "\(id) not on disk") }
        #expect(asked.allSatisfy { $0.hasSuffix("640x640bb.jpg") })
        #expect(kept.fetched == art.ids.count && kept.failed == 0 && kept.onDisk == 0)
    }

    /// CTO point 2: the fetch asks exactly the cover that the main menu asks on the phone.
    @Test func theFetchAsksTheSameCoverAsTheMainMenu() {
        let s = phone()
        let large = Self.cover("B", 640), small = Self.cover("B", 300)
        #expect(OfflineCovers.mainArtID(Self.song("b1", album: "B"), smallStandsIn: false) == large)
        #expect(OfflineCovers.mainArtID(Self.song("b1", album: "B"), smallStandsIn: true) == small)
        // A track with no large cover: the default one, as `MainArt.coverID` shows it.
        #expect(OfflineCovers.mainArtID(Track(id: "x", title: "x", artist: "a", duration: 1, coverID: small), smallStandsIn: false) == small)
        #expect(s.downloadedArt.ids.contains(large) && s.downloadedArt.ids.contains(Self.cover("R", 640))
                && s.downloadedArt.ids.contains(Self.cover("Road", 640)))
        // #1355: the strip's default cover of each downloaded album is kept too.
        #expect(s.downloadedArt.ids.contains(small))
    }

    @Test func onlyTheDownloadedAppleMusicCovers() {
        let s = phone()
        // A and C are not downloaded: never fetched.
        #expect(!s.downloadedArt.ids.contains(Self.cover("A", 640)) && !s.downloadedArt.ids.contains(Self.cover("C", 640)))
        #expect(s.downloadedArt.albums >= 1 && s.downloadedArt.playlists == 1)  // B (and R, with the playlist albums); Road
        // Before a downloaded read: nothing.
        #expect(phone(downloaded: nil).downloadedArt.ids.isEmpty)
        // A Spotify cover never goes to disk.
        var spotify = phone()
        spotify.library[0].tracks.append(Track(id: "s1", title: "s", artist: "a", duration: 1, coverID: String(repeating: "ab", count: 20),
                                                album: Album(id: "spotify:album:s", name: "S"), largeCoverID: String(repeating: "cd", count: 20)))
        send(&spotify, .downloadedRead(DownloadedSet(songs: ["b1", "r1", "s1"], playlists: ["road"])))
        #expect(spotify.downloadedArt.ids.allSatisfy(CoverDisk.keeps))
        // The Mac has no Offline Mode and no disk store.
        var mac = phone()
        mac.platform = .mac
        #expect(mac.downloadedArt.ids.isEmpty)
    }

    @Test func aCoverOnDiskIsNotFetchedAgainAndAFailureIsCounted() async {
        let b = Self.cover("B", 640), r = Self.cover("R", 640), x = Self.cover("X", 640)
        let disk = FakeStore([b: Data("old".utf8)])
        let net = Network(failing: [x])
        let kept = await OfflineCovers.keep([b, r, x, r, "spotify-id"], disk: disk, fetch: { await net.fetch($0) }, valid: { !$0.isEmpty })
        #expect(kept == OfflineCovers.Kept(onDisk: 1, fetched: 1, failed: 1, bytes: Data(("image " + r).utf8).count))
        #expect(await net.asked.sorted() == [r, x].sorted())  // B was on disk; R once; no Spotify
        #expect(await disk.saved[b] == Data("old".utf8))
        #expect(await disk.saved[x] == nil)
    }

    @Test func bytesThatAreNoImageAreNotKept() async {
        let r = Self.cover("R", 640)
        let disk = FakeStore()
        let kept = await OfflineCovers.keep([r], disk: disk, fetch: { _ in Data("html".utf8) }, valid: { _ in false })
        #expect(kept.failed == 1 && kept.fetched == 0)
        #expect(await disk.saved[r] == nil)
    }

    @Test func atMostTwoFetchesRunAtOnce() async {
        let ids = (0..<9).map { Self.cover("N\($0)", 640) }
        let net = Network()
        let kept = await OfflineCovers.keep(ids, disk: FakeStore(), fetch: { await net.fetch($0) }, valid: { _ in true })
        #expect(kept.fetched == 9)
        #expect(await net.most <= OfflineCovers.parallel)
    }

    actor Calls {
        var n = 0
        func next() -> Int { n += 1; return n }
    }

    /// Codex on #1029: Low Data Mode (or no network) during a run stops it before the next batch.
    @Test func aRunStopsWhenTheNetworkIsNoLongerFit() async {
        let ids = (0..<6).map { Self.cover("N\($0)", 640) }
        let net = Network()
        let calls = Calls()
        let kept = await OfflineCovers.keep(ids, disk: FakeStore(), go: { await calls.next() <= 1 },
                                            fetch: { await net.fetch($0) }, valid: { _ in true })
        #expect(kept.fetched == OfflineCovers.parallel && kept.left == 6 - OfflineCovers.parallel)
        #expect(await net.asked.count == OfflineCovers.parallel)
        #expect(OfflineCovers.line(albums: 6, playlists: 0, covers: 6, strip: 0, kept: kept).hasSuffix(", left 4"))
    }

    /// Codex on set 130 (#1034): a playlist or library read that lands after the downloaded read
    /// (or during a run) brings covers that the last run did not have. The read key changes, so
    /// the phone runs again; with no new read it does not.
    @Test func aReadAfterTheRunBringsItsCoversToDiskToo() {
        var s = phone()
        s.loadedTracks = [Playlist.libraryID]  // Road is not read yet
        let first = s.downloadedArt
        let ran = s.offlineCoversReadKey
        #expect(!OfflineCovers.rearm(ranWith: nil, now: ran))  // before a run, the downloaded read arms it
        #expect(!OfflineCovers.rearm(ranWith: ran, now: s.offlineCoversReadKey))  // nothing new: no run
        s.loadedTracks.insert("road")  // the Road read lands
        #expect(OfflineCovers.rearm(ranWith: ran, now: s.offlineCoversReadKey))
        #expect(s.downloadedArt.ids.count > first.ids.count)
        #expect(s.downloadedArt.ids.contains(Self.cover("R", 640)))
        // A read again of a list with more songs (the same lists, all read) also runs again.
        let again = s.offlineCoversReadKey
        s.library[1].tracks.append(Self.song("r2", album: "R2"))
        #expect(OfflineCovers.rearm(ranWith: again, now: s.offlineCoversReadKey))
        // A new playlist in the library too.
        let more = s.offlineCoversReadKey
        s.library.append(Playlist(id: "gym", name: "Gym", tracks: []))
        #expect(OfflineCovers.rearm(ranWith: more, now: s.offlineCoversReadKey))
        // Codex on #1036: a read again that only brings covers (the same lists and songs, as
        // after `askRereadForCovers`) also runs again.
        let covers = s.offlineCoversReadKey
        var road = s.library[1]
        road.tracks[0].largeCoverID = Self.cover("R-new", 640)
        s.library[1] = road
        #expect(OfflineCovers.rearm(ranWith: covers, now: s.offlineCoversReadKey))
        #expect(s.downloadedArt.ids.contains(Self.cover("R-new", 640)))
    }

    @Test func theLogLines() {
        #expect(OfflineCovers.line(albums: 2, playlists: 1, covers: 6, strip: 3, kept: .init(onDisk: 1, fetched: 5, failed: 0, bytes: 410_000))
                == "offline covers: downloaded albums 2, playlists 1, covers 6 (strip 3), on disk 1, fetched 5, failed 0, 0.4 MB")
        #expect(OfflineCovers.emptyLine(covers: 1, large: 1, memory: 0, disk: 0, loading: 0, network: false)
                == "main art: empty, covers 1, asked large 1 default 0, in memory 0, on disk 0, loading 0, network no")
    }

    /// The disk store's own check: from its index, and a use, so the trim keeps it.
    @Test func theDiskStoreSaysWhatItHas() async throws {
        let folder = CoverDiskTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let r = Self.cover("R", 640)
        let store = DiskCoverStore(folder: folder)
        #expect(await !store.has(r))
        await store.store(Data("image".utf8), for: r)
        #expect(await store.has(r))
        // Codex on #1029: iOS emptied the Caches folder while the app slept: fetched again.
        try FileManager.default.removeItem(at: store.fileURL(for: r))
        #expect(await !store.has(r))
        let net = Network()
        let kept = await OfflineCovers.keep([r], disk: store, fetch: { await net.fetch($0) }, valid: { _ in true })
        #expect(kept.fetched == 1 && kept.onDisk == 0)
        #expect(FileManager.default.fileExists(atPath: store.fileURL(for: r).path))
    }

    // MARK: #1355 (P3, Jason OK 16:27 JST 12-25): the album strip's covers offline

    /// RED first: offline, Cover Flow shows the downloaded library album B and the Road playlist.
    /// The side covers draw the default (300 px) cover (`CoverSize`: the large one only within
    /// `coverFlowLargeNear` of the middle). The keep run puts only the large covers on disk, so
    /// offline the side covers show only if the cover store still has them.
    @Test func theStripsDefaultCoversOfTheDownloadedMusicGoToDiskToo() {
        let s = phone()
        var offline = s
        send(&offline, .networkPath(satisfied: false), now: 10)
        send(&offline, .tick, now: 10 + AppState.offlineWait)
        #expect(offline.downloadedOnly)
        let strip = offline.coverFlowAlbums.compactMap { offline.albumCovers[$0.id] }
        #expect(strip.contains(Self.cover("B", 300)))  // R is a playlist-only album: shown with the All list only
        let kept = Set(s.downloadedArt.ids)
        for id in strip { #expect(kept.contains(id), "\(id) is not kept on disk") }
        #expect(s.downloadedArt.strip >= Set(strip).count)
    }

    /// Codex on set #1357 (1): a downloaded read that changes the set while online changes the
    /// key that the phone's protect step follows, so new downloads are marked too.
    @Test func aNewDownloadedSetChangesTheReadKey() {
        var s = phone()
        let before = s.offlineCoversReadKey
        send(&s, .downloadedRead(DownloadedSet(songs: ["b1", "r1", "c1"], playlists: ["road"])))
        #expect(s.downloaded?.songs.contains("c1") == true)
        #expect(s.offlineCoversReadKey != before)
        let after = s.offlineCoversReadKey
        send(&s, .downloadedRead(DownloadedSet(songs: ["b1", "r1", "c1"], playlists: ["road"])))  // the same set
        #expect(s.offlineCoversReadKey == after)
    }

    /// Codex on set #1357 (2): a partly downloaded album whose songs carry two cover addresses.
    /// The strip draws the album's cover from its first song with one (`albumCovers`), not from
    /// the first downloaded song, so that is the cover kept, at both sizes.
    @Test func aPartlyDownloadedAlbumKeepsTheCoverTheStripDraws() {
        var s = phone()
        var b0 = Self.song("b0", album: "B")
        b0.coverID = Self.cover("B-first", 300)
        b0.largeCoverID = Self.cover("B-first", 640)
        s.library[0].tracks.insert(b0, at: 0)  // the album's first song, not downloaded
        #expect(s.albumCovers["applemusic:album:B"] == Self.cover("B-first", 300))
        let ids = s.downloadedArt.ids
        #expect(ids.contains(Self.cover("B-first", 300)))
        #expect(ids.contains(Self.cover("B-first", 640)))
    }

    /// Build 185 (log only): 9 equal keep lines in 28 s. A run that fetched, failed or left
    /// nothing, with the same numbers, writes no line.
    @Test func theKeepLineComesOnlyWhenItSaysSomethingNew() {
        var gate = OfflineCovers.LineGate()
        let same = OfflineCovers.Kept(onDisk: 20)
        #expect(gate.line(albums: 8, playlists: 3, covers: 20, strip: 9, kept: same)
                == "offline covers: downloaded albums 8, playlists 3, covers 20 (strip 9), on disk 20, fetched 0, failed 0, 0.0 MB")
        #expect(gate.line(albums: 8, playlists: 3, covers: 20, strip: 9, kept: same) == nil)
        #expect(gate.line(albums: 9, playlists: 3, covers: 22, strip: 10, kept: .init(onDisk: 22)) != nil)  // other numbers
        #expect(gate.line(albums: 9, playlists: 3, covers: 22, strip: 10, kept: .init(onDisk: 21, fetched: 1, bytes: 40_000)) != nil)
        #expect(gate.line(albums: 9, playlists: 3, covers: 22, strip: 10, kept: .init(onDisk: 21, fetched: 1, bytes: 40_000)) != nil)  // a fetch: always
        #expect(gate.line(albums: 9, playlists: 3, covers: 22, strip: 10, kept: .init(onDisk: 21, failed: 1)) != nil)  // a failure: always
        #expect(gate.line(albums: 9, playlists: 3, covers: 22, strip: 10, kept: .init(onDisk: 20, left: 2)) != nil)  // left: always
    }
}

