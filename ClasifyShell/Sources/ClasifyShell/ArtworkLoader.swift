import ClasifyCore
import ClasifySkins
import CoreGraphics
import Foundation
import ImageIO

/// Loads album covers from Spotify's image CDN and Apple's image server (`CoverURL`), and Apple
/// Music library covers from iTunesLibrary (`AppleMusicArt`, in the Mac app, through `libraryImage`),
/// for the skins. It keeps them in memory only: an NSCache of about 50 images, and a URLSession
/// with no URL cache, so nothing goes to disk.
@MainActor @Observable
public final class ArtworkLoader {
    /// Bumped when a cover arrives. `image(for:)` reads it, so a skin that asked redraws.
    private var arrived = 0
    private let cache = NSCache<NSString, CGImage>()
    /// The covers on screen or next to show, held outside the NSCache. NSCache can
    /// drop any cover at any time, for example under memory pressure. When it dropped the playing
    /// cover, each redraw loaded it again and showed the square for a moment: the blink.
    @ObservationIgnored private var kept: [String: CGImage] = [:]
    /// The cover IDs that `kept` holds: the playing track's, the next track's, the main menu's
    /// and the ones Cover Flow draws.
    @ObservationIgnored private var wanted: Set<String> = []
    /// The main menu covers that the panel shows: the last set with a cover in memory. The
    /// panel keeps them until a cover of the new set loads, so they stay wanted until then.
    @ObservationIgnored private var mainShown: Set<String> = []
    /// The first cover IDs of `mainShown` (`MainArt.firstCoverID`: the default covers, or the
    /// large ones with `largeCovers`). The panel decides when to switch sets from these
    /// only, so this check must too.
    @ObservationIgnored private var mainShownDefaults: Set<String> = []
    /// The set before `mainShown`, kept while the panel fades from it, until `fadeEnds`.
    @ObservationIgnored private var mainFading: Set<String> = []
    @ObservationIgnored private var fadeEnds = ContinuousClock.now
    /// When the main menu closed. Its covers stay on screen while the next screen slides in.
    @ObservationIgnored private var leftMainAt: ContinuousClock.Instant?
    @ObservationIgnored private var loading: Set<String> = []
    /// When each cover arrived, so the main menu shows a large cover only from the turn after it loads.
    @ObservationIgnored private var arrivedAt: [String: Double] = [:]
    /// When a cover last failed and how many times in a row, so it is not asked for again on
    /// every redraw. It loads again after `Retry.coverWait`: 5 s after the first failure, 30 s
    /// after the second (CLA-202).
    @ObservationIgnored private var failedAt: [String: (at: ContinuousClock.Instant, count: Int)] = [:]
    /// CLA-235 (log only): the playlists' cover IDs with each playlist's name, so the play log
    /// tells how each playlist cover load ended. Set by `prefetchNext`.
    @ObservationIgnored private var playlistCovers: [String: String] = [:]
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    /// Reads an Apple Music library cover (persistent ID, side in pixels) in memory. CLA-202:
    /// the Mac app passes `AppleMusicArt`; nil (the phone) means library covers never load.
    private let libraryImage: (@MainActor (UInt64, Int) async -> CGImage?)?

    /// CLA-202: the skin draws the main menu and Now Playing covers large enough to want the
    /// large covers (`CoverSize`), as on the phone. Then the main menu handoff checks the same
    /// covers as the panel (`MainArt.firstCoverID` with no stand-in), and the playing track's
    /// large cover stays in `kept`.
    private let largeCovers: Bool

    /// CLA-202 (Jason 17:34 JST 12-12): where Apple Music covers stay between launches, so they
    /// show before the network answers. The phone passes the store in its Caches folder; nil
    /// (the Mac) keeps every cover in memory only. Spotify covers never go to disk
    /// (`CoverDisk.keeps`).
    private let disk: (any CoverStore)?

    public init(
        libraryImage: (@MainActor (UInt64, Int) async -> CGImage?)? = nil, largeCovers: Bool = false,
        disk: (any CoverStore)? = nil
    ) {
        self.libraryImage = libraryImage
        self.largeCovers = largeCovers
        self.disk = disk
        cache.countLimit = 50
    }

    /// For the skins: `.environment(\.artwork, loader.artwork)`.
    public var artwork: Artwork {
        Artwork({ [self] in image(for: $0) }, pending: { [self] in isLoading($0) }, loadedAt: { [self] in arrivedAt[$0] })
    }

    /// The cover if it is in memory. Else it starts the load and returns nil.
    public func image(for coverID: String) -> CGImage? {
        _ = arrived
        if let image = cached(coverID) { return image }
        load(coverID)
        return nil
    }

    /// The cover is on its way, so a skin can keep showing the cover it had.
    public func isLoading(_ coverID: String) -> Bool {
        _ = arrived  // a load that ends bumps it, also when it fails
        return loading.contains(coverID)
    }

    /// Keeps the playing track's cover, and loads the cover of the track after it, so it shows
    /// at once on Next. The app's ticker calls it every 250 ms.
    public func prefetchNext(in state: AppState) {
        var ids = Self.wantedCovers(in: state, large: largeCovers)
        if state.playlistsLoaded {  // CLA-235
            var names: [String: String] = [:]
            for playlist in state.library {
                for id in [playlist.coverID, playlist.largeCoverID].compactMap({ $0 }) { names[id] = playlist.name }
            }
            if names != playlistCovers { playlistCovers = names }
        }
        ids.formUnion(heldMainCovers(in: state))
        if ids != wanted {
            wanted = ids
            kept = kept.filter { ids.contains($0.key) }
        }
        for id in ids where cached(id) == nil { load(id) }
    }

    /// The covers that the half-screen panel (main menu, Playlists) still shows or fades from, as `MainArtPanel` does:
    /// it switches to a new set once one of its covers is loaded, then fades over 1 s.
    private func heldMainCovers(in state: AppState) -> Set<String> {
        guard state.isHalf(state.top.screen) else {
            let left = leftMainAt ?? .now
            leftMainAt = left
            // The 0.22 s slide, with a margin. The old set only while its fade still runs.
            if ContinuousClock.now - left < .milliseconds(500) {
                return ContinuousClock.now < fadeEnds ? mainShown.union(mainFading) : mainShown
            }
            mainShown = []
            mainShownDefaults = []
            mainFading = []
            return []
        }
        leftMainAt = nil
        // As `MainArtPanel.switches`: a first cover of the new set is loaded, or none of the old.
        let defaults = Set(state.mainArt.compactMap { largeCovers ? $0.largeCoverID ?? $0.coverID : $0.coverID })
        let ids = defaults.union(state.mainArt.compactMap(\.largeCoverID))
        if ids != mainShown
            && (defaults.contains { cached($0) != nil } || !mainShownDefaults.contains { cached($0) != nil }) {
            mainFading = mainShown
            mainShown = ids
            mainShownDefaults = defaults
            fadeEnds = .now + .seconds(2)  // the 1 s fade, with a margin
        }
        return ContinuousClock.now < fadeEnds ? mainShown.union(mainFading) : mainShown
    }

    /// The cover IDs of the playing track and of the track after it, on a half screen the
    /// covers that take turns there, and on Cover Flow the covers it draws, so none of them
    /// drops out of memory and blinks.
    static func wantedCovers(in state: AppState, large: Bool = false) -> Set<String> {
        var ids: Set<String> = []
        // The large covers too, which load in the background when the menu opens.
        if state.isHalf(state.top.screen) {
            ids.formUnion(state.mainArt.flatMap { [$0.coverID, $0.largeCoverID] }.compactMap { $0 })
        }
        // Cover Flow: the middle album and the 7 on each side that `CoverFlowStrip` draws, also
        // behind the song panel.
        if let frame = state.coverFlowFrame {
            let albums = state.coverFlowAlbums, covers = state.albumCovers  // CLA-220: the playlists too
            if !albums.isEmpty {
                let sel = min(max(frame.sel, 0), albums.count - 1)
                for album in albums[max(0, sel - 7)...min(albums.count - 1, sel + 7)] {
                    if let id = covers[album.id] { ids.insert(id) }
                }
            }
            // CLA-202 (the phone): the large covers near the middle that Cover Flow draws.
            if large { ids.formUnion(state.coverFlowLargeCovers) }
        }
        // Pay screen 2b: the cover of the song that waits.
        if state.top.screen == .pay, let id = state.payTrack?.coverID { ids.insert(id) }
        guard let ref = state.current else { return ids }
        if let id = state.track(ref)?.coverID { ids.insert(id) }
        // Now Playing draws the large cover there (`CoverSize.ids`).
        if large, let id = state.track(ref)?.largeCoverID { ids.insert(id) }
        let tracks = state.tracks(in: ref.playlist)
        if let index = tracks.firstIndex(where: { $0.id == ref.track }), index + 1 < tracks.count,
           let next = tracks[index + 1].coverID {
            ids.insert(next)
        }
        return ids
    }

    /// The cover from `kept` or the NSCache. A wanted cover found only in the NSCache goes into `kept`.
    private func cached(_ coverID: String) -> CGImage? {
        if let image = kept[coverID] { return image }
        guard let image = cache.object(forKey: coverID as NSString) else { return nil }
        if wanted.contains(coverID) { kept[coverID] = image }
        return image
    }

    private func load(_ coverID: String) {
        // A Spotify cover ID, an https mzstatic.com Artwork URL, or an Apple Music library
        // cover (`LibraryCover`, read in memory by `AppleMusicArt`). Anything else never loads.
        guard !loading.contains(coverID) else { return }
        let library = libraryImage == nil ? nil : LibraryCover.parse(coverID)
        let url = library == nil ? CoverURL.url(for: coverID) : nil
        guard library != nil || url != nil else { return }
        if let failed = failedAt[coverID], ContinuousClock.now - failed.at < Retry.coverWait(failures: failed.count) { return }
        loading.insert(coverID)
        Task {
            defer { loading.remove(coverID); arrived += 1 }
            var image: CGImage?
            var how = "from disk"  // CLA-235: for the play log
            if let library, let libraryImage {
                image = await libraryImage(library.persistentID, library.side)
            } else if let url {
                // Memory, then disk (the phone only), then the network.
                let got = await CoverDisk.load(coverID, disk: disk, decode: Self.decode) { [session] in
                    let fetched = await Self.fetch(url, with: session)
                    how = fetched.how
                    return fetched.data
                }
                image = got.image
                // Written to disk after the image shows, on the store's own actor.
                if let bytes = got.store, let disk { Task { await disk.store(bytes, for: coverID) } }
            }
            if let name = playlistCovers[coverID] {  // CLA-235: never the URL
                PlayLog.shared.add("playlist cover \(name): " + (image == nil ? "failed, \(how)" : "loaded, \(how)"))
            }
            if let image {
                cache.setObject(image, forKey: coverID as NSString)
                arrivedAt[coverID] = Date.timeIntervalSinceReferenceDate
                if wanted.contains(coverID) { kept[coverID] = image }
                failedAt[coverID] = nil
            } else {
                failedAt[coverID] = (.now, (failedAt[coverID]?.count ?? 0) + 1)
            }
        }
    }

    /// The first image in `data`, or nil when it does not decode.
    private static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// The image bytes, or nil on any failure, and how the load went for the play log (CLA-235:
    /// a status code or an error code, never the URL). It runs off the main actor. The decode of
    /// a cover of about 300 px stays on the main actor, so no image crosses actors.
    private nonisolated static func fetch(_ url: URL, with session: URLSession) async -> (data: Data?, how: String) {
        let result: (Data, URLResponse)
        do {
            result = try await session.data(from: url)
        } catch {
            return (nil, "network error \((error as? URLError)?.code.rawValue ?? -1)")
        }
        let status = (result.1 as? HTTPURLResponse)?.statusCode ?? -1
        guard status == 200 else { return (nil, "status \(status)") }
        return (result.0, "from network, \(result.0.count) bytes")
    }
}
