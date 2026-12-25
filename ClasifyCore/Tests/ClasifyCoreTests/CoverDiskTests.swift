import Foundation
import Testing
@testable import ClasifyCore

/// CLA-202: Apple Music covers on disk on the iPhone. A temporary folder and fakes only; no
/// network.
@MainActor
struct CoverDiskTests {
    static let apple = "https://is1-ssl.mzstatic.com/image/thumb/Music/x/300x300bb.jpg"
    static let appleLarge = "https://is1-ssl.mzstatic.com/image/thumb/Music/x/640x640bb.jpg"
    static let spotify = String(repeating: "ab", count: 20)

    /// A store in memory that counts the calls.
    actor FakeStore: CoverStore {
        var saved: [String: Data] = [:]
        var reads = 0
        init(_ saved: [String: Data] = [:]) { self.saved = saved }
        func data(for coverID: String) async -> Data? { reads += 1; return saved[coverID] }
        func store(_ data: Data, for coverID: String) async { saved[coverID] = data }
    }

    static func folder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("covers-\(UUID().uuidString)", isDirectory: true)
    }

    @Test func onlyAppleMusicCoversGoToDisk() {
        #expect(CoverDisk.keeps(Self.apple))
        #expect(!CoverDisk.keeps(Self.spotify))  // Spotify stays in memory only
        #expect(!CoverDisk.keeps("http://is1-ssl.mzstatic.com/a.jpg"))
        #expect(!CoverDisk.keeps("https://example.com/a.jpg"))
        #expect(!CoverDisk.keeps("applemusic:library:7"))
    }

    @Test func aCoverOnDiskShowsWithNoNetwork() async {
        let disk = FakeStore([Self.apple: Data("disk".utf8)])
        var asked = 0
        let got = await CoverDisk.load(Self.apple, disk: disk, decode: { String(decoding: $0, as: UTF8.self) }) {
            asked += 1
            return Data("net".utf8)
        }
        #expect(got.image == "disk")
        #expect(got.store == nil)
        #expect(asked == 0)  // before the network answers: it is never asked
    }

    @Test func aNewCoverComesFromTheNetworkAndGoesToDisk() async {
        let disk = FakeStore()
        let got = await CoverDisk.load(Self.apple, disk: disk, decode: { String(decoding: $0, as: UTF8.self) }) { Data("net".utf8) }
        #expect(got.image == "net")
        #expect(got.store == Data("net".utf8))
    }

    @Test func aDiskCopyThatDoesNotDecodeLoadsFromTheNetwork() async {
        let disk = FakeStore([Self.apple: Data("bad".utf8)])
        let decode: @MainActor @Sendable (Data) -> String? = { let s = String(decoding: $0, as: UTF8.self); return s == "bad" ? nil : s }
        let got = await CoverDisk.load(Self.apple, disk: disk, decode: decode) { Data("net".utf8) }
        #expect(got.image == "net")
        #expect(got.store == Data("net".utf8))
    }

    @Test func noStoreOrASpotifyCoverStaysMemoryOnly() async {
        let disk = FakeStore([Self.spotify: Data("disk".utf8)])
        let spotify = await CoverDisk.load(Self.spotify, disk: disk, decode: { String(decoding: $0, as: UTF8.self) }) { Data("net".utf8) }
        #expect(spotify.image == "net")
        #expect(spotify.store == nil)
        #expect(await disk.reads == 0)  // the disk is never read for Spotify
        let mac = await CoverDisk.load(Self.apple, disk: nil, decode: { String(decoding: $0, as: UTF8.self) }) { Data("net".utf8) }
        #expect(mac.image == "net")
        #expect(mac.store == nil)
    }

    @Test func aFailedNetworkReadStoresNothing() async {
        let got = await CoverDisk.load(Self.apple, disk: FakeStore(), decode: { String(decoding: $0, as: UTF8.self) }) { nil }
        #expect(got.image == nil)
        #expect(got.store == nil)
    }

    @Test func theStoreKeepsBytesAcrossLaunches() async {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        await DiskCoverStore(folder: folder).store(Data("cover".utf8), for: Self.apple)
        let next = DiskCoverStore(folder: folder)  // a new launch reads the folder
        #expect(await next.data(for: Self.apple) == Data("cover".utf8))
        #expect(await next.data(for: Self.appleLarge) == nil)  // another size is another file
    }

    @Test func theFileNameIsStableAndKeyedByTheWholeURL() {
        let name = DiskCoverStore.fileName(Self.apple)
        #expect(name == DiskCoverStore.fileName(Self.apple))
        #expect(name.count == 32)
        #expect(name != DiskCoverStore.fileName(Self.appleLarge))
    }

    @Test func pastTheLimitTheCoversUsedLeastRecentlyGoFirst() async {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        final class Clock: @unchecked Sendable {  // only the test's one task reads and moves it
            var t = Date(timeIntervalSince1970: 1_000_000)
        }
        let clock = Clock()
        let store = DiskCoverStore(folder: folder, limit: 25, now: { clock.t })
        let a = Self.apple + "?a", b = Self.apple + "?b", c = Self.apple + "?c"
        await store.store(Data(count: 10), for: a); clock.t += 1
        await store.store(Data(count: 10), for: b); clock.t += 1
        _ = await store.data(for: a); clock.t += 1  // a is used again: b is now the oldest
        await store.store(Data(count: 10), for: c)
        #expect(await store.data(for: b) == nil)
        #expect(await store.data(for: a) != nil)
        #expect(await store.data(for: c) != nil)
        #expect(await store.size() == 20)
    }

    /// #1355 RED first: a cover that the keep run put on disk for a downloaded album goes when
    /// newer covers fill the store before the next run, so offline it is missing.
    @Test func aKeptCoverOfTheDownloadedMusicStaysPastTheLimit() async {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        final class Clock: @unchecked Sendable {  // only the test's one task reads and moves it
            var t = Date(timeIntervalSince1970: 1_000_000)
        }
        let clock = Clock()
        let store = DiskCoverStore(folder: folder, limit: 25, now: { clock.t })
        let kept = Self.apple + "?downloaded"
        _ = await OfflineCovers.keep([kept], disk: store, fetch: { _ in Data(count: 10) }, valid: { _ in true })
        for k in 0..<3 {  // browsing online: newer covers come
            clock.t += 1
            await store.store(Data(count: 10), for: Self.apple + "?other\(k)")
        }
        #expect(await store.data(for: kept) != nil)
    }

    @Test func aCoverBiggerThanTheLimitIsNotKept() async {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = DiskCoverStore(folder: folder, limit: 5)
        await store.store(Data(count: 10), for: Self.apple)
        #expect(await store.data(for: Self.apple) == nil)
    }

    // CLA-307: the play log line of the cover store.
    @Test func theLogLineHasTheSizeAndTheCounts() {
        #expect(CoverDisk.line(bytes: 82_449_000, limit: DiskCoverStore.defaultLimit, files: 1234, removed: 3, refused: 1,
                               fromDisk: 340, fromNetwork: 25)
            == "covers on disk: 82.4 MB of 300 MB, 1234 files, 3 removed, 1 refused; since start 340 from disk, 25 from network")
    }

    @Test func theStoreLogsAtStartThenAtMostOneLinePerInterval() async throws {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        final class Lines: @unchecked Sendable {  // only the store's actor appends, one call at a time
            var all: [String] = []
        }
        let lines = Lines()
        let store = DiskCoverStore(folder: folder, limit: 2_000, log: { lines.all.append($0) }, logInterval: .milliseconds(600))
        let started = ContinuousClock.now
        _ = await store.data(for: Self.apple)  // the first read of the folder
        #expect(lines.all == ["covers on disk: 0.0 MB of 0 MB, 0 files, 0 removed, 0 refused; since start 0 from disk, 0 from network"])
        // A full store: each of 300 covers trims an old one. No line per cover.
        await store.store(Data(count: 2_001), for: Self.apple)  // over the limit: refused
        for i in 1...300 { await store.store(Data(count: 10), for: Self.apple + "?\(i)") }
        _ = await store.data(for: Self.apple + "?300")
        // Counted turns, not a fixed 1.5 s: on a busy runner the store's line comes later (#1320 follow-up).
        let last = "covers on disk: 0.0 MB of 0 MB, 200 files, 100 removed, 1 refused; since start 1 from disk, 300 from network"
        for _ in 0..<500 where lines.all.last != last { try await Task.sleep(for: .milliseconds(10)) }
        #expect(lines.all.last == last)
        // The start, then one line per 600 ms at most: the bound grows with the time it really took.
        let elapsed = ContinuousClock.now - started
        let most = 2 + Int(Double(elapsed.components.seconds) / 0.6 + Double(elapsed.components.attoseconds) / 6e17)
        #expect(lines.all.count >= 2 && lines.all.count <= most, "\(lines.all.count) lines in \(elapsed)")
        // No change: no new line.
        let count = lines.all.count
        try await Task.sleep(for: .milliseconds(1_000))
        #expect(lines.all.count == count)
    }

    @Test func aRefusedFirstCoverLogsTheCoversAlreadyOnDisk() async throws {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        await DiskCoverStore(folder: folder, limit: 2_000).store(Data(count: 10), for: Self.apple)
        final class Lines: @unchecked Sendable {  // only the store's actor appends, one call at a time
            var all: [String] = []
        }
        let lines = Lines()
        let store = DiskCoverStore(folder: folder, limit: 2_000, log: { lines.all.append($0) }, logInterval: .milliseconds(100))
        await store.store(Data(count: 2_001), for: Self.apple + "?big")  // the first call: refused
        // Counted turns, not a fixed 0.5 s: on a busy runner the line comes later (#1320 follow-up).
        let line = "covers on disk: 0.0 MB of 0 MB, 1 files, 0 removed, 1 refused; since start 0 from disk, 0 from network"
        for _ in 0..<500 where lines.all.last != line { try await Task.sleep(for: .milliseconds(10)) }
        #expect(lines.all.last == line)
    }
}
