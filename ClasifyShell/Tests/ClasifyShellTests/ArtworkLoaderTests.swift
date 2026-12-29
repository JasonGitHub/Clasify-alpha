import ClasifyCore
import CoreGraphics
import Foundation
import ImageIO
import Testing
import ClasifyShell

/// The cover loader with a fake cover fetch (`ArtworkLoader.CoverFetch`): no network, no disk.
/// Each test fails when its old fault is put back (Jason's OK 17:00 JST 12-26, the CTO's card).
@Suite(.serialized) @MainActor struct ArtworkLoaderTests {
    /// The fake network: counts each fetch by address, and fails the first `failFirst` fetches
    /// of an address. Its bytes are a real 4 x 4 PNG, so the loader decodes a real image.
    final class FakeNet: @unchecked Sendable {
        // Safe: every read and write holds `lock`.
        private let lock = NSLock()
        private var counts: [String: Int] = [:]
        private let failFirst: Int
        init(failFirst: Int = 0) { self.failFirst = failFirst }

        func count(_ coverID: String) -> Int { lock.withLock { counts[coverID] ?? 0 } }

        var fetch: ArtworkLoader.CoverFetch {
            { [self] url in
                let n = lock.withLock { () -> Int in
                    counts[url.absoluteString, default: 0] += 1
                    return counts[url.absoluteString]!
                }
                return n <= failFirst ? nil : Self.png
            }
        }

        static let png: Data = {
            let context = CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.setFillColor(red: 0.2, green: 0.6, blue: 0.3, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
            let data = NSMutableData()
            let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)!
            CGImageDestinationAddImage(destination, context.makeImage()!, nil)
            CGImageDestinationFinalize(destination)
            return data as Data
        }()
    }

    static func cover(_ name: String) -> String { "https://is1-ssl.mzstatic.com/image/thumb/Test/\(name)/300x300bb.jpg" }
    static let a = cover("a"), b = cover("b")

    /// The phone's loader (a Cover Flow ring, so the phone's rules), with the fake fetch.
    static func phoneLoader(_ net: FakeNet) -> ArtworkLoader { ArtworkLoader(preload: 3, fetch: net.fetch) }

    /// A state on `screen` whose main menu panel shows the song with cover `a`.
    static func state(_ screen: Screen) -> AppState {
        var state = AppState()
        state.stack = [Frame(screen: screen)]
        state.mainArt = [Track(id: "t1", title: "Song", artist: "Artist", duration: 200, coverID: a)]
        return state
    }

    /// Waits until no load of `ids` runs (at most 3 s).
    static func settle(_ loader: ArtworkLoader, _ ids: [String]) async {
        for _ in 0..<300 where ids.contains(where: loader.isLoading) {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(!ids.contains(where: loader.isLoading))
    }

    /// The 153 loop (#1134, set 155; the reloads of CLA-379): a view that asks for a cover no
    /// screen uses starts no fetch on the phone, and a cover in use is fetched once over many
    /// beats and redraws. Old fault put back: `image(for:)` loads any cover it is asked for.
    @Test func aCoverNotInUseIsNeverFetchedAndACoverInUseOnlyOnce() async {
        let net = FakeNet(), loader = Self.phoneLoader(net), main = Self.state(.main)
        loader.prefetchNext(in: main)
        await Self.settle(loader, [Self.a])
        for _ in 0..<20 { _ = loader.image(for: Self.b) }  // a view built but not shown asks
        for _ in 0..<10 {
            loader.prefetchNext(in: main)  // the 250 ms beat
            _ = loader.image(for: Self.a)  // the panel's redraw
        }
        await Self.settle(loader, [Self.a, Self.b])
        #expect(net.count(Self.b) == 0)
        #expect(net.count(Self.a) == 1)
        #expect(loader.image(for: Self.a) != nil)
    }

    /// #698 (CLA-202): a cover whose fetch failed is not fetched again on every redraw, and is
    /// fetched again after `Retry.coverWait` (5 s after the first failure), then shows. Old
    /// fault put back: a failed cover waits 30 s.
    @Test func aFailedCoverIsFetchedAgainAfterFiveSecondsNotOnEachRedraw() async throws {
        let net = FakeNet(failFirst: 1), loader = Self.phoneLoader(net), main = Self.state(.main)
        loader.prefetchNext(in: main)
        await Self.settle(loader, [Self.a])
        #expect(net.count(Self.a) == 1)
        #expect(loader.hasFailed(Self.a))
        for _ in 0..<10 {
            loader.prefetchNext(in: main)
            _ = loader.image(for: Self.a)
        }
        #expect(net.count(Self.a) == 1)  // no fetch on each redraw
        try await Task.sleep(for: .milliseconds(5300))
        loader.prefetchNext(in: main)
        await Self.settle(loader, [Self.a])
        #expect(net.count(Self.a) == 2)
        #expect(loader.image(for: Self.a) != nil)
        #expect(!loader.hasFailed(Self.a))
    }

    /// #1123 (set 153; plan 2 fix 1): at a pop to the main menu, the store's cover shift holds
    /// the panel's covers in the same turn, so the panel's first ask loads its cover (on the
    /// phone a cover not held starts no load). Old fault put back: the hold waits for the beat.
    @Test func aPopToTheMainMenuHoldsItsCoversBeforeThePanelAsks() async {
        let net = FakeNet(), loader = Self.phoneLoader(net)
        loader.prefetchNext(in: Self.state(.now))  // Now Playing: the main menu's cover is in no use
        await Self.settle(loader, [Self.a])
        #expect(net.count(Self.a) == 0)
        loader.coversShifted(in: Self.state(.main))  // the pop (`Store.onCoversShift`), before any beat
        #expect(loader.isLoading(Self.a))  // held and loading in the same turn, before the panel asks
        _ = loader.image(for: Self.a)  // the panel's first draw
        await Self.settle(loader, [Self.a])
        #expect(net.count(Self.a) == 1)
        #expect(loader.image(for: Self.a) != nil)
    }

    // MARK: - CLA-416: the main menu's cover at the app start

    /// A cover folder with the picture of each of `covers`, as an earlier run left it.
    static func folder(_ covers: [String]) async throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("covers-\(UUID().uuidString)", isDirectory: true)
        let store = DiskCoverStore(folder: folder)
        for cover in covers { await store.store(FakeNet.png, for: cover) }
        for cover in covers {
            let there = await store.has(cover)
            try #require(there)
        }
        return folder
    }

    /// The first draw after the start finds the last run's cover, with no wait. Without the start's
    /// read (the app before), the first ask gives nothing and starts no load: the blank moment.
    @Test func theLastRunsCoverIsThereAtTheFirstDraw() async throws {
        let folder = try await Self.folder([Self.a]), net = FakeNet(), main = Self.state(.main)
        defer { try? FileManager.default.removeItem(at: folder) }
        let before = ArtworkLoader(disk: DiskCoverStore(folder: folder), preload: 3, fetch: net.fetch)
        #expect(before.image(for: Self.a) == nil && !before.isLoading(Self.a))
        let loader = ArtworkLoader(disk: DiskCoverStore(folder: folder), preload: 3, fetch: net.fetch)
        loader.appStarted(in: main)
        #expect(loader.image(for: Self.a) != nil && !loader.isLoading(Self.a))
        #expect(net.count(Self.a) == 0)
    }

    /// The phone draws the large covers. One that is not on disk loads at once, and the next one that is there shows.
    @Test func aCoverThatIsNotOnDiskLoadsAtOnceAndTheNextOneShows() async throws {
        let folder = try await Self.folder([Self.b]), net = FakeNet()
        defer { try? FileManager.default.removeItem(at: folder) }
        var main = Self.state(.main)
        main.mainArt = [Track(id: "1", title: "Song", artist: "Artist", duration: 1, coverID: Self.cover("s"), largeCoverID: Self.a),
                        Track(id: "2", title: "Song", artist: "Artist", duration: 1, coverID: Self.cover("t"), largeCoverID: Self.b)]
        let loader = ArtworkLoader(largeCovers: true, disk: DiskCoverStore(folder: folder), preload: 3, fetch: net.fetch)
        loader.appStarted(in: main)
        #expect(loader.image(for: Self.b) != nil)
        #expect(loader.image(for: Self.a) == nil && loader.isLoading(Self.a))
        await Self.settle(loader, [Self.a, Self.b])
        #expect(loader.image(for: Self.a) != nil && net.count(Self.a) == 1 && net.count(Self.b) == 0)
    }

    /// A start that does not open the main menu (Hello, the login) reads nothing.
    @Test func aStartOnAnotherScreenReadsNothing() async throws {
        let folder = try await Self.folder([Self.a]), net = FakeNet()
        defer { try? FileManager.default.removeItem(at: folder) }
        let loader = ArtworkLoader(disk: DiskCoverStore(folder: folder), preload: 3, fetch: net.fetch)
        loader.appStarted(in: Self.state(.hello))
        #expect(loader.image(for: Self.a) == nil && !loader.isLoading(Self.a))
    }

    // MARK: - #1453: the picture stored with a song

    /// The phone's library with drawn pictures: counts each ask, and has none for item 2.
    @MainActor final class FakePictures {
        private(set) var asked: [String] = []
        var blue = 0.3
        func image(_ persistentID: UInt64, _ side: Int) -> CGImage? {
            asked.append("\(persistentID) \(side)")
            guard persistentID != 2 else { return nil }
            let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.setFillColor(red: 0.9, green: 0.5, blue: blue, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: side, height: side))
            return context.makeImage()
        }
    }

    /// The phone's cover folder: only counts what the loader does with it.
    actor FakeStore: CoverStore {
        private(set) var uses = 0
        func data(for coverID: String) -> Data? { uses += 1; return nil }
        func store(_ data: Data, for coverID: String) { uses += 1 }
    }

    /// `screen` over a library of one song with the own cover of item `pid`.
    static func own(_ pid: UInt64, _ screen: Screen) -> AppState {
        let cover = LibraryCover.covers(persistentID: pid)
        let song = Track(id: "applemusic:song:1", title: "Song", artist: "Artist", duration: 200, coverID: cover.small,
                         album: Album(id: "applemusic:album:1", name: "Album", artist: "Artist"), largeCoverID: cover.large)
        var state = AppState(platform: .phone)
        state.signedIn = true; state.service = .appleMusic; state.words = .appleMusic
        state.library = [Playlist(id: Playlist.libraryID, name: "Library", tracks: [song])]
        state.loadedTracks = [Playlist.libraryID]
        state.stack = [Frame(screen: screen)]
        var small = song
        small.largeCoverID = nil  // the panel asks for one cover here
        state.mainArt = [small]
        return state
    }

    /// The own cover shows, is read once over many beats, and uses neither the network nor the cover folder.
    @Test func anOwnCoverShowsAndStaysInMemory() async {
        let net = FakeNet(), store = FakeStore(), pictures = FakePictures(), main = Self.own(1, .main)
        let loader = ArtworkLoader(libraryImage: { pictures.image($0, $1) }, disk: store, preload: 3, fetch: net.fetch)
        let id = LibraryCover.covers(persistentID: 1).small
        for _ in 0..<5 {
            loader.prefetchNext(in: main)
            await Self.settle(loader, [id])
        }
        #expect(loader.image(for: id)?.width == 300)
        #expect(pictures.asked == ["1 300"])
        #expect(net.count(id) == 0)
        #expect(await store.uses == 0)
    }

    /// A picture that iOS does not give is a failed cover (the notes mark), with no ask on each redraw.
    @Test func anOwnCoverThatDoesNotOpenFails() async {
        let pictures = FakePictures(), main = Self.own(2, .main)
        let loader = ArtworkLoader(libraryImage: { pictures.image($0, $1) }, preload: 3)
        let id = LibraryCover.covers(persistentID: 2).small
        for _ in 0..<5 {
            loader.prefetchNext(in: main)
            await Self.settle(loader, [id])
        }
        #expect(loader.image(for: id) == nil && loader.hasFailed(id))
        #expect(pictures.asked == ["2 300"])
    }

    /// Cover Flow's small copy is made from the picture, as it has no file. When the song's picture
    /// changed, the copy changes at its next load; the same picture changes nothing.
    @Test func anOwnCoverGetsASmallCopyThatFollowsThePicture() async {
        let pictures = FakePictures(), main = Self.own(1, .main)
        let id = LibraryCover.covers(persistentID: 1).small
        func loader() -> ArtworkLoader {
            let loader = ArtworkLoader(libraryImage: { pictures.image($0, $1) }, preload: 3)
            loader.tinyOn = true
            return loader
        }
        func waited(_ done: () -> Bool) async -> Bool {
            for _ in 0..<300 where !done() { try? await Task.sleep(for: .milliseconds(10)) }
            return done()
        }
        let same = loader(), changed = loader()
        for loader in [same, changed] {
            // Outside `#expect`: the macro passes each argument through a `@Sendable` closure.
            let started = loader.buildTiny(in: Self.own(1, .coverFlow), file: { _ in nil })
            #expect(started)
            let built = await waited { !loader.tinyBuilding }
            #expect(built)
            #expect(loader.tinyBytes > 0 && loader.tinyVersion == 1)
        }
        same.prefetchNext(in: main)
        await Self.settle(same, [id])
        pictures.blue = 0.8
        changed.prefetchNext(in: main)
        await Self.settle(changed, [id])
        let renewed = await waited { changed.tinyVersion == 2 }
        #expect(renewed)
        #expect(changed.tinyBytes == same.tinyBytes && same.tinyVersion == 1)
    }
}
