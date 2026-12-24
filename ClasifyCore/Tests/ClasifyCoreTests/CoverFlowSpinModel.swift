import Foundation
@testable import ClasifyCore

/// CLA-308: a model of the phone's Cover Flow during a spin, to test the cover loads on Linux.
///
/// It runs the real reducer (wheel steps, the big letter) and the real load decisions
/// (`CoverFlowLoads`, `AppState.coverFlowLoadOrder`). Around them it copies, step by step, the
/// glue of `ArtworkLoader` (ClasifyShell, which has no test target): `image(for:)`,
/// `prefetchNext`, `startLine` and the end of a load. The rest is a model:
/// - the strip (`CoverFlowStrip`): a spring of 0.3 s toward the middle, drawn 60 times a second
///   at the in-between place; each frame asks the covers it draws, as its body does;
/// - the disk (`DiskCoverStore`, an actor): one read at a time, `diskRead` seconds each;
/// - the decode (off the main actor): `decodeSlots` at a time, `decode` seconds each;
/// - memory: `kept` as the loader's, and the NSCache as a store of `CoverMemory.phoneBytes`
///   bytes that drops the cover used longest ago first.
/// Time goes in steps of 1 ms. Every cover is on disk, unless `network` is set (#1114: a fresh
/// install, no cover on disk yet): then each load is a fetch of `network` seconds, `netSlots` at
/// a time (URLSession over HTTP/2 runs many at once), before its decode.
final class CoverFlowSpinModel {
    static let smallCost = CoverMemory.cost(bytesPerRow: 300 * 4, height: 300)
    static let largeCost = CoverMemory.cost(bytesPerRow: 640 * 4, height: 640)

    var diskRead = 0.002
    var decode = 0.008
    var decodeSlots = 3
    /// The wait for the main actor at the end of a load (it draws 60 frames a second).
    var hop = 0.010
    var memoryBytes = CoverMemory.phoneBytes
    /// #1114: a fresh install: no cover is on disk, each load fetches for this many seconds.
    let network: Double?
    var netSlots = 32
    /// #1114 way A (a proposal, not built): the line's own limit for network fetches, in
    /// place of `CoverFlowLoads.inFlight`. Nil: today's line.
    var netLineLimit: Int?
    /// Way A's line loads that run now, by kind (Codex on #1301): network fetches up to
    /// `netLineLimit`, disk reads (covers fetched before) up to `CoverFlowLoads.inFlight`.
    private var lineFetching: Set<String> = []
    private var lineReading: Set<String> = []
    /// #1114: every fetch started (the data used).
    private(set) var fetches = 0
    /// #1114 (Codex on #1301): the covers fetched so far. The phone saves each fetched cover to
    /// disk (`ArtworkLoader.load`, `CoverDisk`), so a later load of one reads the disk.
    private var fetched: Set<String> = []

    private(set) var s: AppState
    private(set) var flow = CoverFlowLoads()
    /// The play log lines that the loader wrote.
    private(set) var log: [String] = []
    private(set) var t = 0.0

    // The loader (`ArtworkLoader`).
    private var kept: Set<String> = []
    private var wanted: Set<String> = []
    private var baseWanted: Set<String> = []
    private var ring: [String] = []
    private(set) var loading: Set<String> = []
    private var memory: [String: (cost: Int, used: Double)] = [:]
    private var memoryTotal = 0
    private var started: [String: Double] = [:]
    // The disk and the decode.
    private var diskLine: [String] = []
    private var diskBusy: (id: String, until: Double)?
    private var decodeLine: [(id: String, diskDone: Double)] = []
    private var netLine: [String] = []
    private var fetching: [(id: String, until: Double)] = []
    /// #1114: the most fetches that ran at the same time.
    private(set) var mostFetching = 0
    private var decoding: [(id: String, diskDone: Double, until: Double)] = []
    private var hopping: [(id: String, diskDone: Double, until: Double)] = []
    private var nextTick = 0.0
    // The strip.
    private(set) var pos: Double
    private var speed = 0.0
    private var nextFrame = 0.0

    // What a person sees: covers drawn with no image while they show (closer than 7 places).
    /// When each shown cover was first seen empty in its current empty run.
    private var emptySince: [Int: Double] = [:]
    /// The longest empty run of a shown cover.
    private(set) var longestShownEmpty = 0.0
    /// For each stop (the strip at rest), the time until every shown cover had its image.
    private(set) var stops: [Double] = []
    private var restSince: Double?
    private var restDone = false
    /// Shown covers counted once a frame, moving and at rest, and how many of them were empty.
    /// "Empty while moving" is `movingEmpty / movingShown`.
    private(set) var movingShown = 0, movingEmpty = 0, restShown = 0, restEmpty = 0
    private var near: Int { AppState.coverFlowPreloadNear }
    /// Today's rule before CLA-308 12-17, for comparing: a cover the strip glides past loads now.
    var todaysRule = false
    /// When each cover last arrived in memory.
    private(set) var arrivedAt: [String: Double] = [:]
    /// Frames in which each place of the strip showed empty.
    private(set) var emptyFrames: [Int: Int] = [:]

    /// The model's names: `count` albums, about the same number for each letter A to Z.
    /// Album i is "<letter> album i", with the small cover "c<i>" and the large one "L<i>".
    /// `playing`: the album number whose first song plays; Cover Flow then opens on it.
    init(albums count: Int = 600, at letter: String = "T", playing: Int? = nil, network: Double? = nil) {
        self.network = network
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        var s = withCoverFlow((0..<count).map { "\(letters[$0 * 26 / count]) album \($0)" })
        s.library[0].tracks = s.library[0].tracks.enumerated().map { i, t in
            var t = t
            t.coverID = "c\(i)"
            t.largeCoverID = "L\(i)"
            return t
        }
        if let playing { s.current = TrackRef(playlist: Playlist.likedSongsID, track: "t\(playing)") }
        send(&s, .select, now: 1000)
        s.top.sel = s.coverFlowAlbums.firstIndex {
            playing.map { "spotify:album:\($0)" } == $0.id || (playing == nil && Album.letter($0.name) == letter)
        } ?? 0
        self.s = s
        pos = Double(s.top.sel)
        prefetch()  // Cover Flow opens
    }

    /// The index of an album number in Cover Flow.
    func index(of album: Int) -> Int? { s.coverFlowAlbums.firstIndex { $0.id == "spotify:album:\(album)" } }

    /// The first album of a letter.
    func first(_ letter: String) -> Int { s.coverFlowAlbums.firstIndex { Album.letter($0.name) == letter } ?? 0 }

    // MARK: The loader's glue, as `ArtworkLoader`

    private func cached(_ id: String) -> Bool {
        if kept.contains(id) { return true }
        guard memory[id] != nil else { return false }
        memory[id]?.used = t
        if wanted.contains(id) { kept.insert(id) }
        return true
    }

    private func idle(_ id: String) -> Bool { !loading.contains(id) && !cached(id) }

    /// `ArtworkLoader.image(for:)`: true when the cover is in memory.
    func image(_ id: String) -> Bool {
        if cached(id) {
            flow.shown(id)
            return true
        }
        switch flow.missed(id, loading: loading.contains(id), wanted: wanted.contains(id), now: t) {
        case .waitInLine: startLine()
        case .loadNow: load(id)
        case .leave: if todaysRule { load(id) }
        }
        return false
    }

    /// `ArtworkLoader.prefetchNext` with `coverFlowMoved`, on the phone, with Cover Flow full screen and no song.
    func prefetch() {
        let ids = Self.wantedCovers(in: s)
        let sel = s.coverFlowFrame?.sel
        log += flow.look(sel: sel, drawn: { s.coverFlowCovers(large: false) }, around: { s.coverFlowCovers(large: true) },
                         visible: { s.coverFlowVisibleCovers }, loading: loading.count, now: t)
        let ring = sel == nil || flow.ringPaused ? [] : s.coverFlowPreload(near: near, ahead: flow.way)
        baseWanted = ids
        let all = ids.union(ring)
        if all != wanted {
            wanted = all
            kept = kept.intersection(all)
        }
        flow.setLine(flow.inVisit ? s.coverFlowLoadOrder(near: flow.ringPaused ? 0 : near, ahead: flow.way) : [],
                     idle: { self.idle($0) })
        for id in ids where !cached(id) && !flow.inLine(id) { load(id) }
        self.ring = ring
        startLine()
    }

    /// `ArtworkLoader.wantedCovers(in:large: true)` with Cover Flow full screen and no pay screen:
    /// Cover Flow's drawn covers, and the playing song's covers and the next song's.
    static func wantedCovers(in s: AppState) -> Set<String> {
        var ids = s.coverFlowCovers(large: true)
        guard let ref = s.current else { return ids }
        if let id = s.track(ref)?.coverID { ids.insert(id) }
        if let id = s.track(ref)?.largeCoverID { ids.insert(id) }
        let tracks = s.tracks(in: ref.playlist)
        if let i = tracks.firstIndex(where: { $0.id == ref.track }), i + 1 < tracks.count, let next = tracks[i + 1].coverID {
            ids.insert(next)
        }
        return ids
    }

    private func startLine() {
        for id in flow.line where !lineFull {
            guard !flow.lineLoads(id), !loading.contains(id), !cached(id), !lineFull(for: id) else { continue }
            if load(id) {
                flow.lineStarted(id)
                if wayA { if onDisk(id) { lineReading.insert(id) } else { lineFetching.insert(id) } }
            }
        }
    }

    private var wayA: Bool { network != nil && netLineLimit != nil }
    private func onDisk(_ id: String) -> Bool { network == nil || fetched.contains(id) }

    /// No load of any kind can start.
    private var lineFull: Bool {
        guard wayA, let netLineLimit else { return flow.lineFull }
        return lineFetching.count >= netLineLimit && lineReading.count >= CoverFlowLoads.inFlight
    }

    /// The load of `id` cannot start: its kind's line is full (way A), or the whole line is.
    private func lineFull(for id: String) -> Bool {
        guard wayA, let netLineLimit else { return flow.lineFull }
        return onDisk(id) ? lineReading.count >= CoverFlowLoads.inFlight : lineFetching.count >= netLineLimit
    }

    @discardableResult
    private func load(_ id: String) -> Bool {
        guard !loading.contains(id) else { return false }
        loading.insert(id)
        flow.started(loading: loading.count)
        started[id] = t
        if onDisk(id) { diskLine.append(id) } else { netLine.append(id); fetches += 1 }
        return true
    }

    /// The end of a load: the decoded cover goes to memory, then the line goes on.
    private func ended(_ id: String, diskDone: Double) {
        let start = started.removeValue(forKey: id) ?? t
        flow.diskLoad(id, total: t - start, disk: diskDone - start)
        let cost = id.hasPrefix("L") ? Self.largeCost : Self.smallCost
        memoryTotal += cost - (memory[id]?.cost ?? 0)
        memory[id] = (cost, t)
        while memoryTotal > memoryBytes, let old = memory.min(by: { $0.value.used < $1.value.used }) {
            memory[old.key] = nil
            memoryTotal -= old.value.cost
        }
        if wanted.contains(id) { kept.insert(id) }
        arrivedAt[id] = t
        flow.arrived(id, now: t)
        loading.remove(id)
        lineFetching.remove(id)
        lineReading.remove(id)
        if flow.loadEnded(id) { startLine() }
    }

    // MARK: Time

    /// One wheel step at the present time, then the loads start at once (`coverFlowMoved`).
    func wheel(_ d: Int) {
        send(&s, .wheel(d), now: 1000 + t)
        prefetch()
    }

    /// A finger flick's crossing (CLA-306): the middle moves one place and the strip shows the
    /// new place at once, with no glide (it follows the finger). The store's `onFlowMoved`
    /// starts the loads.
    func flick() {
        send(&s, .next, now: 1000 + t)
        pos = Double(s.top.sel)
        speed = 0
        prefetch()
    }

    /// MENU: Cover Flow closes and writes its log lines.
    func close() {
        send(&s, .menu, now: 1000 + t)
        prefetch()
    }

    /// Runs the model until `end` seconds.
    func run(until end: Double) {
        while t < end - 1e-9 {
            t = ((t + 0.001) * 1000).rounded() / 1000
            if let busy = diskBusy, busy.until <= t + 1e-9 {
                diskBusy = nil
                decodeLine.append((busy.id, t))
            }
            if diskBusy == nil, !diskLine.isEmpty { diskBusy = (diskLine.removeFirst(), t + diskRead) }
            if let network {  // #1114: the fetches, then the decode
                let landed = fetching.filter { $0.until <= t + 1e-9 }
                fetched.formUnion(landed.map(\.id))
                decodeLine += landed.map { ($0.id, t) }
                fetching.removeAll { $0.until <= t + 1e-9 }
                while fetching.count < netSlots, !netLine.isEmpty { fetching.append((netLine.removeFirst(), t + network)) }
                mostFetching = max(mostFetching, fetching.count)
            }
            hopping += decoding.filter { $0.until <= t + 1e-9 }.map { ($0.id, $0.diskDone, t + hop) }
            decoding.removeAll { $0.until <= t + 1e-9 }
            let done = hopping.filter { $0.until <= t + 1e-9 }
            hopping.removeAll { $0.until <= t + 1e-9 }
            while decoding.count < decodeSlots, !decodeLine.isEmpty {
                let next = decodeLine.removeFirst()
                decoding.append((next.id, next.diskDone, t + decode))
            }
            for d in done { ended(d.id, diskDone: d.diskDone) }
            if t >= nextTick - 1e-9 {
                nextTick += 0.25
                if s.coverFlowFrame != nil { prefetch() }
            }
            step()
            if t >= nextFrame - 1e-9 {
                nextFrame += 1.0 / 60
                draw()
            }
        }
    }

    /// The strip's glide: SwiftUI's `spring(response: 0.3, dampingFraction: 1)` toward the middle,
    /// which keeps its speed when the middle moves again.
    private func step() {
        guard let target = s.coverFlowFrame.map({ Double($0.sel) }) else { return }
        let w = 2 * Double.pi / 0.3
        speed += (-w * w * (pos - target) - 2 * w * speed) * 0.001
        pos += speed * 0.001
    }

    /// One frame of `CoverFlowStrip` (and the middle's `CoverLeap`): it asks the covers it draws.
    private func draw() {
        guard let frame = s.coverFlowFrame else { return }
        let n = s.coverFlowAlbums.count
        let low = max(0, Int(pos.rounded(.down)) - CoverFlowStrip.perSide - 1)
        let high = min(n - 1, Int(pos.rounded(.up)) + CoverFlowStrip.perSide + 1)
        var shownEmpty: Set<Int> = []
        for k in low...max(low, high) {
            let album = albumNumber(k)
            let near = abs(k - Int(pos.rounded())) <= AppState.coverFlowLargeNear
            let has = near ? (image("L\(album)") || image("c\(album)")) : image("c\(album)")
            if !has && abs(Double(k) - pos) < 7 { shownEmpty.insert(k) }
        }
        let middle = albumNumber(frame.sel)
        _ = image("L\(middle)") || image("c\(middle)")
        let atRest = abs(pos - Double(frame.sel)) < 0.01 && abs(speed) < 0.05
        let shown = (low...max(low, high)).filter { abs(Double($0) - pos) < 7 }.count
        if atRest { restShown += shown; restEmpty += shownEmpty.count } else { movingShown += shown; movingEmpty += shownEmpty.count }
        for k in shownEmpty {
            emptyFrames[k, default: 0] += 1
            if emptySince[k] == nil { emptySince[k] = t }
        }
        for (k, since) in emptySince where !shownEmpty.contains(k) {
            longestShownEmpty = max(longestShownEmpty, t - since)
            emptySince[k] = nil
        }
        if atRest {
            if restSince == nil { restSince = t; restDone = false }
            if !restDone, shownEmpty.isEmpty, let since = restSince {
                stops.append(t - since)
                restDone = true
            }
        } else {
            if let since = restSince, !restDone { stops.append(t - since) }  // moved on still empty
            restSince = nil
        }
    }

    private func albumNumber(_ k: Int) -> Int {
        Int(s.coverFlowAlbums[k].id.dropFirst("spotify:album:".count)) ?? 0
    }
}

/// The strip's constants, as `CoverFlowStrip` (ClasifySkins).
enum CoverFlowStrip {
    static let perSide = 6
}
