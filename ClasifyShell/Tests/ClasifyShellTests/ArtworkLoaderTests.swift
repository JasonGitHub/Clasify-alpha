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
}
