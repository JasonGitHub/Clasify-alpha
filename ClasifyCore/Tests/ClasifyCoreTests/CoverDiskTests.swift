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

    @Test func theStoreLogsAtStartAtATrimAndAtEvery50thWrite() async {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        final class Lines: @unchecked Sendable {  // only the store's actor appends, one call at a time
            var all: [String] = []
        }
        let lines = Lines()
        let store = DiskCoverStore(folder: folder, limit: 2_000_000, log: { lines.all.append($0) })
        _ = await store.data(for: Self.apple)  // the first read of the folder
        #expect(lines.all == ["covers on disk: 0.0 MB of 2 MB, 0 files, 0 removed, 0 refused; since start 0 from disk, 0 from network"])
        await store.store(Data(count: 2_000_001), for: Self.apple)  // over the limit: refused
        for i in 1...49 { await store.store(Data(count: 10), for: Self.apple + "?\(i)") }
        _ = await store.data(for: Self.apple + "?1")
        #expect(lines.all.count == 1)  // no line per cover
        await store.store(Data(count: 10), for: Self.apple + "?50")
        #expect(lines.all.last == "covers on disk: 0.0 MB of 2 MB, 50 files, 0 removed, 1 refused; since start 1 from disk, 50 from network")
        await store.store(Data(count: 1_999_600), for: Self.appleLarge)  // past the limit: old files go
        #expect(lines.all.count == 3)
        #expect(lines.all.last?.hasPrefix("covers on disk: 2.0 MB of 2 MB, ") == true)
        #expect(lines.all.last?.contains(" removed, 1 refused; since start 1 from disk, 51 from network") == true)
        #expect(lines.all.last?.contains(" 0 removed") == false)
    }
}
