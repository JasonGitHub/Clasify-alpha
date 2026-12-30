import ClasifyCore
import ClasifySkins
import CoreGraphics
import Foundation
import ImageIO
import QuartzCore

/// Loads album covers from Spotify's image CDN and Apple's image server (`CoverURL`), and Apple
/// Music library covers from iTunesLibrary (`AppleMusicArt`, in the Mac app, through `libraryImage`),
/// for the skins. It keeps them in memory only: an NSCache (`CoverMemory`: 50 images on the Mac,
/// 80 MB on the phone), and a URLSession with no URL cache, so nothing goes to disk.
@MainActor @Observable
public final class ArtworkLoader {
    /// Bumped when a cover arrives. `image(for:)` reads it, so a skin that asked redraws.
    private var arrived = 0
    /// The decoded covers: one cache on the Mac, small and large apart on the phone (`CoverCaches`).
    @ObservationIgnored private let caches: CoverCaches<CGImage>
    /// The covers on screen or next to show, held outside the NSCache. NSCache can
    /// drop any cover at any time, for example under memory pressure. When it dropped the playing
    /// cover, each redraw loaded it again and showed the square for a moment: the blink.
    @ObservationIgnored private var kept: [String: CGImage] = [:]
    /// The cover IDs that `kept` holds: the playing track's, the next track's, the main menu's
    /// and the ones Cover Flow draws.
    @ObservationIgnored private var wanted: Set<String> = []
    /// The main menu covers that the panel shows or fades from (plan 3 PR 1: the rules are in the core).
    @ObservationIgnored private var mainHold = MainArtHold()
    /// Plan 3 PR 3 (the phone): covers that left the covers in use, held while their screen slides out.
    @ObservationIgnored private var leaveHold = CoverLeaveHold()
    /// Plan 3 PR 3: covers held but not loaded now: a leaving screen's, and the strip's under Now
    /// Playing after the flight. Kept when in memory; no beat or view starts their load.
    @ObservationIgnored private var holdOnly: Set<String> = []
    @ObservationIgnored private var loading: Set<String> = []
    /// When each cover arrived, so the main menu shows a large cover only from the turn after it loads.
    @ObservationIgnored private var arrivedAt: [String: Double] = [:]
    /// When a cover last failed and how many times in a row, so it is not asked for again on
    /// every redraw. It loads again after `Retry.coverWait`: 5 s after the first failure, 30 s
    /// after the second (CLA-202).
    @ObservationIgnored private var failedAt: [String: (at: ContinuousClock.Instant, count: Int)] = [:]
    /// CLA-235 (log only): the playlists' cover IDs with each playlist's ID, so the play log
    /// tells how each playlist cover load ended. Set by `prefetchNext`.
    @ObservationIgnored private var playlistCovers: [String: String] = [:]
    /// CTO 12-18 (log only, the phone): the same covers loading again and again (`CoverReloads`).
    @ObservationIgnored private var reloads = CoverReloads()
    /// Cover reload loop, plan 2 (log only): where a load of a cover that is not held comes from.
    @ObservationIgnored private var asker = NotHeldAsker()
    /// Plan 2 part 2 (log only): the state of the last tick, to tell a Cover Flow album's cover or
    /// a playlist's cover among the loads that are not held, and the kind of each such load in flight.
    @ObservationIgnored private var askerState: AppState?
    @ObservationIgnored private var notHeldKinds: [String: NotHeldAsker.Kind] = [:]
    /// Set 139 fault 1 (log only, the phone): the cover loads of the first run's exit.
    @ObservationIgnored private var exitLoads = FirstRunExitLoads()
    /// CLA-308 (the phone): Cover Flow's small covers read ahead around the middle, in load
    /// order (`AppState.coverFlowPreload`). Empty when the ring is off or Cover Flow is closed.
    @ObservationIgnored private var ring: [String] = []
    /// CLA-308 (the phone): Cover Flow's load line, its middle's moves and its visit log
    /// (`CoverFlowLoads`). Never observed: the draw writes it.
    @ObservationIgnored private var flow = CoverFlowLoads()
    /// CLA-308 (log only, the phone): the glide frame-time measure that the skin and the display
    /// link share. The loader adds its lookup time and the loads that end, and writes the line
    /// when Cover Flow closes. Nil (the Mac) measures nothing.
    @ObservationIgnored public var glide: CoverFlowGlideProbe?
    /// The wanted covers other than the ring (playing, next, menu, drawn), which a memory warning keeps.
    @ObservationIgnored private var baseWanted: Set<String> = []
    /// CLA-308 part 1 (the phone): the small copy of every Cover Flow cover (`TinyCoverTier`).
    @ObservationIgnored private let tiny = TinyCoverTier()
    /// Each Cover Flow cover ID (small and large) and the key its small copy is kept under.
    @ObservationIgnored private var tinyKey: [String: String] = [:]
    /// The app turns the small copies on (`Features.coverFlowTiny`, `CoverFlowTiny.Builds.on`).
    /// Off, no copy is made from a loaded cover either. A memory warning turns it off.
    @ObservationIgnored public var tinyOn = false
    /// A build of the small copies runs.
    public var tinyBuilding: Bool { tiny.isBuilding }
    /// Runs when a build of the small copies ends (the app writes its memory line then).
    public var tinyBuilt: (@MainActor () -> Void)? {
        get { tiny.built }
        set { tiny.built = newValue }
    }
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration)
    }()

    /// Reads an Apple Music library cover (persistent ID, side in pixels) in memory. CLA-202:
    /// the Mac app passes `AppleMusicArt`, the phone `PhoneOwnPictures` (#1453); with nil, library
    /// covers never load. Their pictures never go to `disk`.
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

    /// CLA-308: how many places on each side of Cover Flow's middle the small covers load ahead.
    /// The phone passes `AppState.coverFlowPreloadNear`; 0 (the Mac) loads only the drawn ones.
    private let preload: Int

    /// CLA-308 (log only): a fixed start for the visit log's times.
    private static let clockStart = ContinuousClock.now

    /// CLA-308: seconds since `clockStart`, for `flow`.
    private static var now: Double { (ContinuousClock.now - clockStart).inSeconds }

    /// The Simulator walk only (`SIM_WALK`, plan builder4/sim-walk): cover bytes for a URL in
    /// place of the network. Nil everywhere else: covers come from the network as before.
    public typealias CoverFetch = @Sendable (URL) async -> Data?
    private let coverFetch: CoverFetch?

    public init(
        libraryImage: (@MainActor (UInt64, Int) async -> CGImage?)? = nil, largeCovers: Bool = false,
        disk: (any CoverStore)? = nil, preload: Int = 0, fetch: CoverFetch? = nil
    ) {
        coverFetch = fetch
        self.libraryImage = libraryImage
        self.largeCovers = largeCovers
        self.disk = disk
        self.preload = preload
        // CLA-308: the phone (the one with a Cover Flow ring) counts bytes, the Mac 50 covers.
        caches = CoverCaches(phone: preload > 0)  // cover memory way B: small and large apart on the phone
        flow = CoverFlowLoads(phone: preload > 0)  // #1114: way A's 16 line loads on the phone only
    }

    /// For the skins: `.environment(\.artwork, loader.artwork)`.
    public var artwork: Artwork {
        Artwork({ [self] in image(for: $0) }, pending: { [self] in isLoading($0) }, loadedAt: { [self] in arrivedAt[$0] },
                soft: { [self] in softImage(for: $0) }, failed: { [self] in hasFailed($0) })
    }

    /// #1232: the cover's last load failed, or it is an ID that never loads (`load`'s rule).
    public func hasFailed(_ coverID: String) -> Bool {
        _ = arrived  // a load that ends bumps it, also when it fails
        guard failedAt[coverID] == nil else { return true }
        let library = libraryImage == nil ? nil : LibraryCover.parse(coverID)
        return library == nil && CoverURL.url(for: coverID) == nil
    }

    /// #1232 (log only): the play log line when Now Playing shows the square for a song with a
    /// cover: for each asked cover, its kind and whether it is in memory, loading, wanted, held
    /// only, or failed lately. No cover IDs, song IDs or names. Reads state only: starts no load.
    public func squareLine(_ ask: NowCoverSquareAsk) -> String {
        let asks = ask.ids.map { id in
            NowCoverSquare.Ask(kind: NowCoverSquare.kind(id), inMemory: kept[id] != nil || caches.object(id) != nil,
                               pending: loading.contains(id), wanted: wanted.contains(id), heldOnly: holdOnly.contains(id),
                               failed: hasFailed(id))
        }
        return NowCoverSquare.line(asks, lastSame: ask.lastSame, afterFlight: ask.afterFlight, age: ask.age)
    }

    /// CLA-308 part 1: the small copy of a Cover Flow cover, or nil. It starts no load.
    public func softImage(for coverID: String) -> CGImage? {
        _ = arrived  // a batch of new copies bumps it
        guard tinyOn else { return nil }
        return tiny.image(tinyKey[coverID] ?? coverID)
    }

    /// The small copies' decoded bytes (for the memory line).
    public var tinyBytes: Int { tiny.bytes }

    /// Tiny on disk (Jason decided 2026-12-19 15:34 JST): reads the copies' file (off the main
    /// actor) and keeps its copies where there is none yet; the skins redraw. Copies dropped
    /// during the read (a sign-out, a memory warning) are not brought back. The play-log line.
    public func readTiny(from file: TinyCoverFile) async -> String {
        let generation = tiny.generation
        let read = await file.read()
        // CLA-385 (log only): the copies go into memory on the main actor, a span.
        MainWork.shared.measure("covers:tiny load") {
            if let copies = read.copies, generation == tiny.generation, tiny.load(copies) > 0 { arrived += 1 }
        }
        return read.line
    }

    /// Counts the changes of the copies in memory (`TinyCoverWrites`).
    public var tinyVersion: Int { tiny.version }

    /// Writes the copies of `state`'s Cover Flow items, the nearest first, to the file (off the
    /// main actor; here only the list of keys is made). The play-log line; nil with no copy.
    public func writeTiny(to file: TinyCoverFile, in state: AppState) async -> String? {
        let copies = MainWork.shared.measure("covers:tiny copies") {  // CLA-385 (log only)
            tiny.copies(for: CoverFlowTiny.items(in: state).map(\.key))
        }
        guard !copies.isEmpty else { return nil }
        return await file.write(copies)
    }

    /// CLA-308 part 1: makes the small copies of `state`'s Cover Flow covers that are not made
    /// yet, from their files on disk (`file`: the file of a cover ID, nil when it has none).
    /// The app calls it when `CoverFlowTiny.Builds` says so. `starting` runs just before a build
    /// starts (the app's memory line), and `tinyBuilt` when it ends; neither runs when there is
    /// nothing to build. False then, or when a build still runs.
    @discardableResult
    public func buildTiny(in state: AppState, file: @escaping @Sendable (String) -> URL?, starting: () -> Void = {}) -> Bool {
        guard tinyOn, !tiny.isBuilding else { return false }
        let items = CoverFlowTiny.items(in: state)
        for item in items {
            for id in item.sources { tinyKey[id] = item.key }
        }
        tiny.keepOnly(Set(items.map(\.key)))  // tiny on disk: a changed cover's old copy goes
        let missing = items.filter { tiny.image($0.key) == nil }
        guard !missing.isEmpty else { return false }
        starting()
        tiny.build(missing, file: file, own: { [libraryImage] id in  // #1453
            guard let libraryImage, let own = LibraryCover.parse(id) else { return nil }
            return await libraryImage(own.persistentID, own.side).map { TinyCoverTier.TinyImage(image: $0) }
        }, added: { [weak self] in self?.tinyAdded() })
        return true
    }

    /// New copies are in: the skins redraw now, during a glide at most every 100 ms
    /// (`CoverFlowTiny.Redraws`); the rest at the app's tick (`flushTiny`).
    private func tinyAdded() {
        if tinyRedraws.added(now: Self.now, gliding: glide?.gliding == true) { arrived += 1 }
    }

    /// The app's tick: copies held in a glide are drawn, at most every 100 ms while it runs.
    public func flushTiny() {
        if tinyRedraws.flush(now: Self.now, gliding: glide?.gliding == true) { arrived += 1 }
    }

    @ObservationIgnored private var tinyRedraws = CoverFlowTiny.Redraws()

    /// Smooth moves C2 (Jason's OK 19:38 JST 12-19): true while the phone's display link runs
    /// (a screen move, a hold, a glide). Then cover arrivals redraw once per frame (`flushArrivals`
    /// at each link tick and at its end), never later than `ArrivalBatch.maxWait`. Nil (the Mac):
    /// each arrival redraws at once, as before.
    @ObservationIgnored public var framed: (@MainActor () -> Bool)?
    @ObservationIgnored private var arrivals = ArrivalBatch()

    /// A load ended (its picture is in memory, or it failed): the skins redraw now, or at the
    /// next frame while the link runs.
    private func landedArrival() {
        let waited = arrivals.waiting
        if arrivals.landed(at: CACurrentMediaTime(), framed: framed?() == true) {
            arrived += 1
        } else if !waited {
            // A frame that does not come (the link stopped) never holds the redraw past `maxWait`.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(ArrivalBatch.maxWait))
                self?.flushArrivals()
            }
        }
    }

    /// Smooth moves C2: a display link frame or its end: the arrivals that waited redraw now.
    public func flushArrivals() {
        if arrivals.frame() { arrived += 1 }
    }

    /// Sign-out: the copies and their keys go (the next account has other covers).
    public func dropTiny() {
        tiny.drop()
        tinyKey = [:]
        tinyOn = false
        tinyRedraws = CoverFlowTiny.Redraws()
    }

    /// The cover if it is in memory. Else it starts the load and returns nil.
    public func image(for coverID: String) -> CGImage? {
        _ = arrived
        // CLA-308 (log only): the lookup's time, while the strip glides.
        let lookupStart = glide == nil ? 0 : CACurrentMediaTime()
        defer {
            if let glide {
                let now = CACurrentMediaTime()
                glide.lookedUp(now - lookupStart, at: now)
            }
        }
        if let image = cached(coverID) {
            flow.shown(coverID)
            // CLA-399 (log only): the first new cover a half screen's panel draws.
            if HalfCoverClock.shared.watching, let line = HalfCoverClock.shared.shown(coverID) { PlayLog.shared.add(line) }
            if startOpen, let line = firstDraw.shown(coverID, at: CACurrentMediaTime()) {  // CLA-416 (log only)
                startOpen = false
                PlayLog.shared.add(line)
            }
            return image
        }
        // CTO 12-18 (log only): a cover whose soft copy shows in its place is not counted as empty.
        let soft = tinyOn && tiny.image(tinyKey[coverID] ?? coverID) != nil
        switch flow.missed(coverID, loading: loading.contains(coverID), wanted: wanted.contains(coverID), soft: soft, now: Self.now) {
        case .waitInLine: startLine()  // CLA-308 plan 2: a Cover Flow cover waits its turn in the line.
        case .loadNow:
            // Plan 3 PR 3, Rule 1 (the phone; the 153 loop): a view starts a load only for a cover
            // in use (`wanted`: `AppState.coversInUse`, the leave hold, the panel and the Cover Flow
            // ring). Any other ask, such as a view that is built but not shown, gets memory or nothing.
            if preload > 0, !wanted.contains(coverID) || holdOnly.contains(coverID) {
                let now = Date.timeIntervalSinceReferenceDate
                if let line = reloads.askedNoLoad(notHeldAsk(coverID, at: now).kind, now: now) { PlayLog.shared.add(withCache(line)) }
            } else {
                load(coverID, via: .view)
            }
        case .leave: break  // CLA-308 (12-17): a cover the strip only glides past starts no load
        }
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
        if preload > 0, let line = reloads.tick(now: Date.timeIntervalSinceReferenceDate) { PlayLog.shared.add(withCache(line)) }
        if preload > 0, let line = exitLoads.exit(Self.firstRunExits(state, now: Date.timeIntervalSinceReferenceDate)) {
            PlayLog.shared.add(line)
        }
        var ids = Self.wantedCovers(in: state, large: largeCovers)
        // Plan 3 PR 3: the leaving screen's covers stay held while it slides out (the phone).
        // Held only: the beat starts no load for them (Codex on #1130: a Cover Flow cover that left
        // the line must not start outside the line's limit).
        var leaving: Set<String> = []
        if preload > 0 {
            let inUse = ids
            ids = leaveHold.held(inUse: inUse, now: CACurrentMediaTime())
            leaving = ids.subtracting(inUse)
            // Codex on #1130: the strip under Now Playing is held for the flight back, not loaded.
            leaving.formUnion(state.coversHeldForTheFlightBack(large: largeCovers, now: Date.timeIntervalSinceReferenceDate))
        }
        holdOnly = leaving
        if state.playlistsLoaded {  // CLA-235
            var lists: [String: String] = [:]
            for playlist in state.library {
                for id in [playlist.coverID, playlist.largeCoverID].compactMap({ $0 }) { lists[id] = playlist.id }
            }
            if lists != playlistCovers { playlistCovers = lists }
        }
        let held = heldMainCovers(in: state)
        ids.formUnion(held)
        if preload > 0 {  // cover reload loop, plan 2 (log only): what a load that is not held comes from
            let covers = { (tracks: [ClasifyCore.Track]) in Set(tracks.flatMap { [$0.coverID, $0.largeCoverID] }.compactMap { $0 }) }
            let playing = state.current.flatMap { state.track($0) }.map { covers([$0]) } ?? []
            asker.saw(mainArt: covers(state.mainArt), nextArt: covers(state.nextArt), held: held,
                      playing: playing, at: Date.timeIntervalSinceReferenceDate)
            reloads.screen = NotHeldAsker.screenName(state.top.screen, half: state.isHalf(state.top.screen))
            askerState = state  // a copy: its lists are shared, not copied
        }
        let ring = preload > 0 ? flowRing(in: state) : []
        baseWanted = ids
        let all = ids.union(ring)
        if all != wanted {
            wanted = all
            kept = kept.filter { all.contains($0.key) }
        }
        flow.setLine(preload > 0 && flow.inVisit
                     ? state.coverFlowLoadOrder(near: flow.ringPaused ? 0 : preload, ahead: flow.way,
                                                 now: Date.timeIntervalSinceReferenceDate) : [],
                     idle: { self.idle($0) })
        // The covers in the line start from it, in its order.
        for id in ids where cached(id) == nil && !flow.inLine(id) && !holdOnly.contains(id) { load(id, via: .tick) }
        self.ring = ring
        startLine()
    }

    /// Covers flow (first run, `Effect.firstRunMenuCovers`): loads the first main menu's covers
    /// into memory (and, on the phone, onto disk) and returns when each one is in memory or its
    /// load ended (also a failure, or an ID that never loads). They are kept while the main menu
    /// holds them (`heldMainCovers`), so it opens with them drawn. The flow never waits past its
    /// cap: the reducer ends the part when the cap comes, whatever this returns.
    public func prefetch(_ ids: [String]) async {
        for id in ids where cached(id) == nil { load(id, via: .firstRun) }
        while ids.contains(where: { loading.contains($0) }) {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    /// CLA-308: the cover neither loads nor is in memory.
    private func idle(_ coverID: String) -> Bool { !loading.contains(coverID) && cached(coverID) == nil }

    /// Play log memory line: covers held by strong reference (the NSCache has no count) and
    /// cover loads in flight.
    public var memoryCounts: (held: Int, loading: Int) { (kept.count, loading.count) }

    /// CLA-365 (log only): where the best of the covers that may show is now (Now Playing takes
    /// the large one or the default one standing in): in memory, as a file of the disk store
    /// (the phone), or neither. Only looks: no use date, no move into `kept`, no load.
    public func coverPlace(_ coverIDs: [String?]) -> DownloadedLines.Cover {
        let ids = coverIDs.compactMap { $0 }
        if ids.contains(where: { kept[$0] != nil || caches.object($0) != nil }) { return .memory }
        if let disk = disk as? DiskCoverStore, ids.contains(where: {
            CoverDisk.keeps($0) && FileManager.default.fileExists(atPath: disk.fileURL(for: $0).path)
        }) {
            return .disk
        }
        return .noCover
    }

    /// Play log memory line (the phone): runs after Cover Flow's close lines.
    @ObservationIgnored public var onCoverFlowClosed: (@MainActor () -> Void)?

    /// CLA-308 (the phone): Cover Flow opened or its middle moved. Starts the loads at once,
    /// not on the next 250 ms tick. The Mac (no ring) does nothing here.
    public func coverFlowMoved(in state: AppState) {
        guard preload > 0 else { return }
        prefetchNext(in: state)
    }

    /// Cover reload loop, plan 2 fix 1 (152 log: "main art now" loaded while not held): the top
    /// screen or the main menu's cover sets changed (`Store.onCoversShift`). Sets the covers to
    /// hold now, not at the next 250 ms beat, so a pop to the main menu holds the panel's covers in
    /// the turn the panel asks for them. The Mac (no ring, one cache) does nothing here.
    public func coversShifted(in state: AppState) {
        guard preload > 0 else { return }
        MainWork.shared.measure("covers:shift") { prefetchNext(in: state) }
    }

    /// CLA-416 (Jason: the half cover is blank for a moment at the app start): the app started and
    /// `state` shows the main menu with the last run's covers. The first of them that is on disk is
    /// read and decoded here, on the main actor, so the first frame draws it; the others load now.
    /// Before, a view's ask started no load (no cover was held yet), so each load waited for the
    /// first 250 ms beat, and then for the disk store's index and a decode in the background.
    /// One file, at the start only; the covers that load later keep off the main actor.
    public func appStarted(in state: AppState) {
        guard preload > 0, state.isHalf(state.top.screen) else { return }
        let start = CACurrentMediaTime()
        let first = state.mainArt.compactMap { OfflineCovers.mainArtID($0, smallStandsIn: !largeCovers) }
        firstDraw.started(Set(first), at: start)
        startOpen = !first.isEmpty
        if let store = disk as? DiskCoverStore {
            for id in first where CoverDisk.keeps(id) {
                guard let data = try? Data(contentsOf: store.fileURL(for: id)), CoverDisk.isWhole(data), let image = Self.decodeNow(data)?.image else { continue }
                caches.store(image, key: id, width: image.width, height: image.height,
                             cost: CoverMemory.cost(bytesPerRow: image.bytesPerRow, height: image.height))
                arrivedAt[id] = Date.timeIntervalSinceReferenceDate
                firstDraw.readAtStart(id, seconds: CACurrentMediaTime() - start)
                Task { _ = await store.has(id) }  // this read counts as a use, for the store's trim
                break
            }
        }
        coversShifted(in: state)
    }
    @ObservationIgnored private var firstDraw = FirstCoverDraw()
    /// `firstDraw` waits for its cover: a cheap check for the lookup.
    @ObservationIgnored private var startOpen = false

    /// The ring for this state, and the play log's Cover Flow counts. Writes two lines when Cover Flow closes.
    private func flowRing(in state: AppState) -> [String] {
        let sel = state.coverFlowFrame?.sel
        let lines = flow.look(sel: sel, drawn: { state.coverFlowCovers(large: false) }, around: { state.coverFlowCovers(large: true) },
                              visible: { state.coverFlowVisibleCovers }, noCover: { state.coverFlowAlbumsWithNoCover },
                              loading: loading.count, now: Self.now)
        for line in lines { PlayLog.shared.add(line) }
        // CLA-308 (log only): Cover Flow closed (its lines came): the glide line of the visit.
        if !lines.isEmpty, let glide {
            let gaps = glide.glide.gapsLine()  // build 139 log: read before `close` starts a new measure
            if let line = glide.close() { PlayLog.shared.add(line) }
            if let gaps { PlayLog.shared.add(gaps) }
        }
        if sel == nil, !lines.isEmpty { onCoverFlowClosed?() }  // play log memory line, after the close lines
        guard sel != nil else { return [] }
        return flow.ringPaused ? [] : state.coverFlowPreload(near: preload, ahead: flow.way)
    }

    /// Starts the line's loads in its order, until `CoverFlowLoads.inFlight` disk reads or
    /// `CoverFlowLoads.fetchesInFlight` loads in all run (#1114).
    private func startLine() {
        for id in flow.line where !flow.lineFull {
            guard !flow.lineLoads(id), !loading.contains(id), cached(id) == nil else { continue }
            if load(id, via: .line) { flow.lineStarted(id) }
        }
    }

    /// The covers that the half-screen panel (main menu, Playlists) still shows or fades from
    /// (`MainArtHold`, in the core since plan 3 PR 1).
    private func heldMainCovers(in state: AppState) -> Set<String> {
        mainHold.held(in: state, large: largeCovers, now: CACurrentMediaTime()) { cached($0) != nil }
    }

    /// The covers the screens draw now (`AppState.coversInUse`, in the core since plan 3 PR 1).
    static func wantedCovers(in state: AppState, large: Bool = false,
                             now: Double = Date.timeIntervalSinceReferenceDate) -> Set<String> {
        state.coversInUse(large: large, now: now)
    }

    /// Set 139 (log only): the first run's exit fade runs, from the exit to its end (`doneAt`).
    static func firstRunExits(_ state: AppState, now: Double) -> Bool {
        state.firstRunFade && state.firstRun.exited && state.firstRun.doneAt.map { now < $0 } == true
    }

    /// The cover from `kept` or the NSCache. A wanted cover found only in the NSCache goes into `kept`.
    private func cached(_ coverID: String) -> CGImage? {
        if let image = kept[coverID] { return image }
        guard let image = caches.object(coverID) else { return nil }
        if wanted.contains(coverID) { kept[coverID] = image }
        return image
    }

    /// Cover reloads field (log only): the reloads line with the NSCache's count at its end.
    private func withCache(_ line: String) -> String {
        line + ", " + caches.line()
    }

    /// Plan 2 (log only): where a load of a cover that is not held comes from.
    private func notHeldAsk(_ coverID: String, at now: Double) -> NotHeldAsker.Ask {
        let state = askerState
        return asker.ask(coverID, at: now, coverFlowAlbum: {
            guard let state else { return false }
            return state.albumCovers.values.contains(coverID) || state.albumLargeCovers.values.contains(coverID)
        }, playlistCover: {
            state?.library.contains { $0.coverID == coverID || $0.largeCoverID == coverID } ?? false
        })
    }

    /// Starts the cover's load. False when it does not start: already loading, an ID that
    /// never loads, or a failure too recent to try again.
    @discardableResult
    private func load(_ coverID: String, via: NotHeldAsker.Via) -> Bool {
        // A Spotify cover ID, an https mzstatic.com Artwork URL, or an Apple Music library
        // cover (`LibraryCover`, read in memory by `AppleMusicArt`). Anything else never loads.
        guard !loading.contains(coverID) else { return false }
        let library = libraryImage == nil ? nil : LibraryCover.parse(coverID)
        let url = library == nil ? CoverURL.url(for: coverID) : nil
        guard library != nil || url != nil else { return false }
        if let failed = failedAt[coverID], ContinuousClock.now - failed.at < Retry.coverWait(failures: failed.count) {
            return false
        }
        loading.insert(coverID)
        flow.started(loading: loading.count)
        exitLoads.started(coverID)  // set 139 (log only): counts only while the first run's exit runs
        let held = wanted.contains(coverID)
        let now = Date.timeIntervalSinceReferenceDate
        let ask = preload > 0 && !held ? notHeldAsk(coverID, at: now) : nil
        if let ask { notHeldKinds[coverID] = ask.kind }
        if preload > 0, let line = reloads.started(coverID, now: now, arrivedAt: arrivedAt[coverID], wanted: held,
                                                   notHeld: ask, via: via) {
            PlayLog.shared.add(withCache(line))
        }
        let started = ContinuousClock.now
        Task {
            defer {
                // CLA-385 (log only): a load's end on the main actor, a span in the move lines.
                MainWork.shared.measure("covers:load end") {
                    loading.remove(coverID)
                    notHeldKinds[coverID] = nil
                    landedArrival()  // smooth moves C2: once per frame while the display link runs
                    // CLA-308: a line load ended, so the next cover in the line can start.
                    if flow.loadEnded(coverID) { startLine() }
                }
            }
            var image: CGImage?
            var how = "from disk"  // CLA-235: for the play log
            if let library, let libraryImage {
                image = await libraryImage(library.persistentID, library.side)
            } else if let url {
                // Memory, then disk (the phone only), then the network.
                // CLA-308: the phone decodes off the main thread, so a Cover Flow spin does not
                // decode JPEGs in its draw. The Mac keeps the lazy decode of before.
                let offMain = preload > 0
                var diskDone: ContinuousClock.Instant?  // CLA-308 log: the first decode follows the disk read
                let decode: @MainActor (Data) async -> CGImage? = { data in
                    if diskDone == nil { diskDone = .now }
                    if offMain { return await Self.decodeOffMain(data)?.image }
                    return Self.decode(data)
                }
                let got = await CoverDisk.load(coverID, disk: disk, decode: decode) { [session, coverFetch] in
                    // #1114 way A: not on disk, so a line load fetches now; its disk read place
                    // is free for the next cover in the line.
                    if flow.lineFetches(coverID) { startLine() }
                    let fetched = await Self.fetch(url, with: session, or: coverFetch)
                    how = fetched.how
                    return fetched.data
                }
                image = got.image
                // CLA-385 (log only): the load's own work back on the main actor, a span.
                MainWork.shared.measure("covers:load back") {
                    if image != nil, how == "from disk", disk != nil, CoverDisk.keeps(coverID), let diskDone {
                        flow.diskLoad(coverID, total: (ContinuousClock.now - started).inSeconds, disk: (diskDone - started).inSeconds)
                    }
                    // Written to disk after the image shows, on the store's own actor.
                    if let bytes = got.store, let disk { Task { await disk.store(bytes, for: coverID) } }
                }
            }
            if let playlist = playlistCovers[coverID] {  // CLA-235: never the URL
                PlayLog.shared.add("playlist cover \(PlayLog.shared.playlist(playlist)): " + (image == nil ? "failed, \(how)" : "loaded, \(how)"))
            }
            MainWork.shared.measure("cover arrived") {  // first-run freezes, smooth moves (log only): the arrival's own work
            if let image {
                let cost = CoverMemory.cost(bytesPerRow: image.bytesPerRow, height: image.height)
                // Cover memory way B: the phone keeps small and large covers apart (`CoverCaches`).
                caches.store(image, key: coverID, width: image.width, height: image.height, cost: cost)
                // Plan 2 (log only): a large cover that is not held, its size in pixels.
                if preload > 0, let kind = notHeldKinds[coverID], CoverMemory.isLarge(width: image.width, height: image.height) {
                    reloads.notHeldLanded(kind, width: image.width, height: image.height, bytesPerRow: image.bytesPerRow,
                                          address: NotHeldAsker.addressSize(coverID))
                }
                arrivedAt[coverID] = Date.timeIntervalSinceReferenceDate
                let source = HalfCoverWatch.source(library: library != nil, how: how)
                HalfCoverClock.shared.arrived(coverID, source: source)  // CLA-399 (log only)
                if startOpen { firstDraw.arrived(coverID, source: source) }  // CLA-416 (log only)
                if wanted.contains(coverID) { kept[coverID] = image }
                failedAt[coverID] = nil
                flow.arrived(coverID, now: Self.now)
                glide?.loadLanded(at: CACurrentMediaTime(), bytes: cost)  // CLA-308, gap fields (log only)
                // CLA-308 part 1: a Cover Flow cover with no small copy gets one from this image.
                if tinyOn, let key = tinyKey[coverID] {
                    tiny.add(key, from: image, renew: key == coverID && LibraryCover.isOne(key)) { [weak self] in self?.tinyAdded() }
                }
            } else {
                failedAt[coverID] = (.now, (failedAt[coverID]?.count ?? 0) + 1)
            }
            }
        }
        return true
    }

    /// Offline main menu (Jason 16:40 JST 12-18): puts the downloaded music's large covers
    /// (`AppState.downloadedArt`) on disk while online, `OfflineCovers.parallel` at a time.
    /// Straight to the disk store: no image goes to memory, so nothing that Cover Flow or the
    /// main menu holds is pushed out of the NSCache. Nil with no disk store (the Mac) or when a
    /// run is still going. The bytes must be an image (its header only, no decode). `go` is asked
    /// before each batch: the run stops when the network is no longer fit.
    public func keepOnDisk(_ ids: [String], go: @escaping @Sendable () async -> Bool) async -> OfflineCovers.Kept? {
        guard let disk, !keeping else { return nil }
        keeping = true
        defer { keeping = false }
        let (session, coverFetch) = (session, coverFetch)
        return await OfflineCovers.keep(ids, disk: disk, go: go, fetch: { id in
            guard let url = CoverURL.url(for: id) else { return nil }
            return await Self.fetch(url, with: session, or: coverFetch).data
        }, valid: { data in
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
            return CGImageSourceGetCount(source) > 0 && CGImageSourceGetType(source) != nil
        })
    }
    @ObservationIgnored private var keeping = false

    /// #1355: marks the covers of the downloaded music in the disk store, so its trim removes
    /// them last (in memory only, no fetch). The phone calls it when a downloaded read lands,
    /// before the keep run. Nothing without a disk store (the Mac).
    public func protectOnDisk(_ ids: [String]) async {
        await disk?.protect(Set(ids))
    }

    /// Offline main menu (log only): the main menu shows the notes mark: none of the covers its
    /// set asks (`MainArt.firstCoverID`) is in memory or loading, 2 s after the set came. One
    /// line per set at most. Numbers and fixed words only.
    public func mainArtEmptyLine(in state: AppState, network: Bool?) -> String? {
        guard state.isHalf(state.top.screen), !state.mainArt.isEmpty else { emptySet = nil; return nil }
        let asked = state.mainArt.compactMap { OfflineCovers.mainArtID($0, smallStandsIn: !largeCovers) }
        guard !asked.isEmpty else { emptySet = nil; return nil }  // #1425: its cover ID is still on its way
        let key = asked.joined(separator: "\n")
        if emptySet?.key != key { emptySet = (key, .now, false) }
        guard let set = emptySet, !set.logged, ContinuousClock.now - set.since >= .seconds(2) else { return nil }
        let memory = asked.filter { cached($0) != nil }.count
        let busy = asked.filter { loading.contains($0) }.count
        guard memory == 0, busy == 0 else { return nil }
        emptySet?.logged = true
        let large = state.mainArt.filter { t in t.largeCoverID != nil && asked.contains(t.largeCoverID ?? "") }.count
        let onDisk = (disk as? DiskCoverStore).map { store in
            asked.filter { CoverDisk.keeps($0) && FileManager.default.fileExists(atPath: store.fileURL(for: $0).path) }.count
        } ?? 0
        return OfflineCovers.emptyLine(covers: asked.count, large: large, memory: 0, disk: onDisk, loading: 0, network: network)
    }
    @ObservationIgnored private var emptySet: (key: String, since: ContinuousClock.Instant, logged: Bool)?

    /// The first image in `data`, or nil when it does not decode.
    private static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// CLA-308: a decoded image. CGImage is immutable, so it is safe to hand to the main actor;
    /// the wrapper only says so to the compiler (as `AppleMusicArt.Image`).
    struct Decoded: @unchecked Sendable { let image: CGImage }

    /// CLA-308 (the phone): the first image in `data`, decoded now and off the main actor
    /// (`kCGImageSourceShouldCacheImmediately`), so its first draw does not decode it on the
    /// main thread. Nil when it does not decode.
    private nonisolated static func decodeOffMain(_ data: Data) async -> Decoded? { decodeNow(data) }

    /// The first image in `data`, decoded before this returns.
    private nonisolated static func decodeNow(_ data: Data) -> Decoded? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        return CGImageSourceCreateImageAtIndex(source, 0, options).map(Decoded.init)
    }

    /// CLA-308 (the phone): iOS warned that memory runs low. The Cover Flow ring leaves `kept`
    /// and stays off until Cover Flow closes; the drawn covers stay. The NSCache drops what it must.
    public func memoryWarning() {
        guard preload > 0 else { return }
        // CLA-308 part 1: the small copies go first, all of them, and stay off; the app decides
        // when they come back (`CoverFlowTiny.Builds`: at most once, at the next visit).
        if tinyOn || tiny.bytes > 0 || tiny.isBuilding {
            PlayLog.shared.add("cover flow: memory warning, small copies dropped (" + String(format: "%.1f MB", Double(tiny.bytes) / 1_000_000) + ")")
            tiny.drop()
            tinyOn = false
            tinyRedraws = CoverFlowTiny.Redraws()
        }
        // Codex on #843: a ring cover that is also the playing or next song's stays.
        let ring = Set(self.ring).subtracting(baseWanted)
        self.ring = []
        wanted.subtract(ring)
        kept = kept.filter { !ring.contains($0.key) }
        flow.memoryWarning(ring: ring, idle: { self.idle($0) })  // the drawn and large covers stay in the line
        PlayLog.shared.add("cover flow: memory warning, read-ahead off until Cover Flow closes")
    }

    /// The image bytes, or nil on any failure, and how the load went for the play log (CLA-235:
    /// a status code or an error code, never the URL). It runs off the main actor. The decode of
    /// a cover of about 300 px stays on the main actor, so no image crosses actors.
    private nonisolated static func fetch(_ url: URL, with session: URLSession, or coverFetch: CoverFetch?) async -> (data: Data?, how: String) {
        if let coverFetch {  // the Simulator walk only
            let data = await coverFetch(url)
            return (data, data.map { "from network, \($0.count) bytes" } ?? "status -1")
        }
        let result: (Data, URLResponse)
        do {
            #if os(iOS)
            result = try await session.data(from: url, delegate: CoverNetMetrics.shared)  // CLA-321 (log only)
            #else
            result = try await session.data(from: url)
            #endif
        } catch {
            return (nil, "network error \((error as? URLError)?.code.rawValue ?? -1)")
        }
        let status = (result.1 as? HTTPURLResponse)?.statusCode ?? -1
        guard status == 200 else { return (nil, "status \(status)") }
        return (result.0, "from network, \(result.0.count) bytes")
    }
}

#if os(iOS)
/// CLA-321 study 2 (log only): the network times of each cover load, into one play log line a
/// minute at most (`CoverNetLog`). Times and counts only: no host, no URL, no address.
private final class CoverNetMetrics: NSObject, URLSessionTaskDelegate, Sendable {
    static let shared = CoverNetMetrics()

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        guard let t = metrics.transactionMetrics.last else { return }
        func ms(_ start: Date?, _ end: Date?) -> Int? {
            guard let start, let end else { return nil }
            return Int(end.timeIntervalSince(start) * 1000)
        }
        let sample = CoverNetSample(
            dns: ms(t.domainLookupStartDate, t.domainLookupEndDate),
            connect: ms(t.connectStartDate, t.secureConnectionStartDate ?? t.connectEndDate),  // TCP or QUIC, before TLS
            tls: ms(t.secureConnectionStartDate, t.secureConnectionEndDate),
            firstByte: ms(t.requestStartDate, t.responseStartDate), reused: t.isReusedConnection,
            ipv6: t.remoteAddress.map { $0.contains(":") }, protocolName: t.networkProtocolName)
        Task { @MainActor in CoverNetMetrics.add(sample) }
    }

    @MainActor private static var log = CoverNetLog()
    @MainActor private static let since = ContinuousClock.now
    @MainActor private static func add(_ sample: CoverNetSample) {
        let now = Double(PlayLog.ms(since: since)) / 1000
        if let line = log.add(sample, now: now) { PlayLog.shared.add(line) }
    }
}
#endif
