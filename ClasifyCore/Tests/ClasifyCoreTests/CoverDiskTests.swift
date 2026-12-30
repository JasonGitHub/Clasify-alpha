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

    /// #1355: when the kept covers alone pass the limit, the limit wins: the least recently
    /// used kept one goes.
    @Test func keptCoversAlonePastTheLimitGoTooOldestFirst() async {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        final class Clock: @unchecked Sendable {  // only the test's one task reads and moves it
            var t = Date(timeIntervalSince1970: 1_000_000)
        }
        let clock = Clock()
        let store = DiskCoverStore(folder: folder, limit: 25, now: { clock.t })
        let ids = (0..<3).map { Self.apple + "?k\($0)" }
        await store.protect(Set(ids))
        for id in ids { await store.store(Data(count: 10), for: id); clock.t += 1 }
        #expect(await store.size() == 20)
        #expect(await store.data(for: ids[0]) == nil)
        #expect(await store.data(for: ids[1]) != nil)
        #expect(await store.data(for: ids[2]) != nil)
    }

    /// #1355 (CTO point 1): a start while online with a full store. The kept set is in memory
    /// only, so before the phone marks it again (when the downloaded read lands) a new cover can
    /// push a kept one out. The next keep run fetches it again, and its line counts it.
    @Test func aRestartBeforeTheKeptSetIsMarkedCanLoseAKeptCoverAndTheRunFetchesItAgain() async {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        final class Clock: @unchecked Sendable {  // only the test's one task reads and moves it
            var t = Date(timeIntervalSince1970: 1_000_000)
        }
        let clock = Clock()
        let kept = Self.apple + "?downloaded"
        let first = DiskCoverStore(folder: folder, limit: 25, now: { clock.t })
        _ = await OfflineCovers.keep([kept], disk: first, fetch: { _ in Data(count: 10) }, valid: { _ in true })
        clock.t += 1
        await first.store(Data(count: 10), for: Self.apple + "?a")
        clock.t += 1
        let restarted = DiskCoverStore(folder: folder, limit: 25, now: { clock.t })  // a new launch: nothing marked
        await restarted.store(Data(count: 10), for: Self.apple + "?b")  // the oldest goes: the kept one
        #expect(await restarted.has(kept) == false)
        let run = await OfflineCovers.keep([kept], disk: restarted, fetch: { _ in Data(count: 10) }, valid: { _ in true })
        #expect(run.fetched == 1 && run.onDisk == 0)
        #expect(await restarted.split().kept.files == 1)
        // Marked as soon as the downloaded read lands: a new cover then pushes out another one.
        clock.t += 1
        await restarted.store(Data(count: 10), for: Self.apple + "?c")
        #expect(await restarted.has(kept))
    }

    /// #1355 (log only): the store's files by cover size, from the calls since start.
    @Test func theSizeLineSplitsTheStoreByCoverSize() async {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let old = DiskCoverStore(folder: folder, limit: 2_000)
        await old.store(Data(count: 400), for: "https://is1-ssl.mzstatic.com/image/thumb/Music/o/640x640bb.jpg")
        let store = DiskCoverStore(folder: folder, limit: 2_000)  // a new launch: that one is not seen yet
        await store.store(Data(count: 100), for: Self.apple)
        await store.store(Data(count: 300), for: Self.appleLarge)
        await store.store(Data(count: 50), for: "https://is1-ssl.mzstatic.com/image/thumb/Music/x/100x100bb.jpg")
        await store.protect([Self.appleLarge])
        let split = await store.split()
        #expect(split.small == .init(files: 1, bytes: 100) && split.large == .init(files: 1, bytes: 300))
        #expect(split.other == .init(files: 1, bytes: 50) && split.unseen == .init(files: 1, bytes: 400))
        #expect(split.kept == .init(files: 1, bytes: 300))
        var line = CoverDisk.Split()
        line.small = .init(files: 40, bytes: 1_400_000)
        line.large = .init(files: 12, bytes: 1_310_000)
        line.unseen = .init(files: 900, bytes: 90_100_000)
        line.kept = .init(files: 6, bytes: 520_000)
        #expect(line.line == "covers on disk by size: 300 px 40 (1.4 MB), 640 px 12 (1.3 MB), other 0 (0.0 MB), "
            + "not seen since start 900 (90.1 MB); kept for downloaded music 6 (0.5 MB)")
        #expect(CoverDisk.side(Self.apple) == 300 && CoverDisk.side(Self.appleLarge) == 640 && CoverDisk.side("https://x/a.jpg") == 0)
    }

    /// #1355 (log only): the size line comes with the first "covers on disk" line, then on its
    /// own timer, also when nothing changes (build 185: one line before the log's window, none after).
    @Test func theSizeLineComesAtStartThenOnItsOwnTimer() async throws {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        final class Lines: @unchecked Sendable {  // the lock guards `lines`: the store appends, the test reads
            private let lock = NSLock()
            private var lines: [String] = []
            func append(_ line: String) { lock.lock(); lines.append(line); lock.unlock() }
            func count(_ prefix: String) -> Int {
                lock.lock(); defer { lock.unlock() }
                return lines.filter { $0.hasPrefix(prefix) }.count
            }
            var sizes: Int { count("covers on disk by size: ") }
            var totals: Int { count("covers on disk: ") }
        }
        let lines = Lines()
        let store = DiskCoverStore(folder: folder, limit: 2_000, log: { lines.append($0) },
                                   logInterval: .milliseconds(20), splitEvery: .milliseconds(150))
        _ = await store.data(for: Self.apple)
        // With the first line. #1507: on a slow runner the 150 ms timer can already add a second size line.
        #expect(lines.sizes >= 1 && lines.totals == 1)
        await store.store(Data(count: 10), for: Self.apple)  // a change: a "covers on disk" line, no size line of its own
        for _ in 0..<300 where lines.totals < 2 { try await Task.sleep(for: .milliseconds(10)) }
        // Nothing changes from here: the size line still comes on its timer.
        for _ in 0..<300 where lines.sizes < 3 { try await Task.sleep(for: .milliseconds(10)) }
        #expect(lines.sizes >= 3)
        #expect(lines.totals == 2)  // no "covers on disk" line without a change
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
            == "covers on disk: 82.4 MB of 500 MB, 1234 files, 3 removed, 1 refused; since start 340 from disk, 25 from network")
    }

    @Test func theStoreLogsAtStartThenAtMostOneLinePerInterval() async throws {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        final class Lines: @unchecked Sendable {  // only the store's actor appends, one call at a time
            var lines: [String] = []
            /// The "covers on disk:" lines (#1355: the size line has its own test).
            var all: [String] { lines.filter { $0.hasPrefix("covers on disk: ") } }
            func append(_ line: String) { lines.append(line) }
        }
        let lines = Lines()
        let store = DiskCoverStore(folder: folder, limit: 2_000, log: { lines.append($0) }, logInterval: .milliseconds(600))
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
            var lines: [String] = []
            /// The "covers on disk:" lines (#1355: the size line has its own test).
            var all: [String] { lines.filter { $0.hasPrefix("covers on disk: ") } }
            func append(_ line: String) { lines.append(line) }
        }
        let lines = Lines()
        let store = DiskCoverStore(folder: folder, limit: 2_000, log: { lines.append($0) }, logInterval: .milliseconds(100))
        await store.store(Data(count: 2_001), for: Self.apple + "?big")  // the first call: refused
        // Counted turns, not a fixed 0.5 s: on a busy runner the line comes later (#1320 follow-up).
        let line = "covers on disk: 0.0 MB of 0 MB, 1 files, 0 removed, 1 refused; since start 0 from disk, 0 from network"
        for _ in 0..<500 where lines.all.last != line { try await Task.sleep(for: .milliseconds(10)) }
        #expect(lines.all.last == line)
    }
}
