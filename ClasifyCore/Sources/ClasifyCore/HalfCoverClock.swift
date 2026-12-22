import Foundation
import Synchronization

/// CLA-399 (log only, a proof line: remove before 1.0): how long the covers of a half screen
/// (Artists, Playlists, Albums) take from the moment the selection rests (`AppState.artRow`
/// takes the row) to the moment the panel draws the first of the new covers, and where that
/// time goes. One line per rest that gets its covers drawn:
/// "artist covers: rest -> first cover 840 ms (read 610 ms, order 12 ms, library read running no,
/// reads waiting 2, cover network), library 148 songs"
/// and one line when a read answers for a row that the selection already left:
/// "artist covers: late for a passed artist, read 1200 ms, reads waiting 3".
/// Numbers and fixed words only: no names, no IDs. In memory only.
public struct HalfCoverWatch: Sendable, Equatable {
    /// What the library says about one list's read (Apple Music artists): the time of the
    /// list's order build, whether the library read still ran when it started, the library's songs.
    public struct LibraryParts: Sendable, Equatable {
        public var orderMs: Int, running: Bool, songs: Int
        public init(orderMs: Int, running: Bool, songs: Int) {
            self.orderMs = orderMs; self.running = running; self.songs = songs
        }
    }

    struct Watch: Sendable, Equatable {
        var kind: String
        var list: String
        var restAt: Double
        var readMs: Int?
        var waiting: Int?
        var library: LibraryParts?
        /// The cover IDs (default and large) of the covers picked for the row; empty until then.
        var covers: Set<String> = []
        /// Where each of `covers` came from, when it landed after the pick.
        var sources: [String: String] = [:]
    }

    struct Read: Sendable, Equatable {
        var kind: String
        var start: Double
        var waiting: Int
    }

    private(set) var watch: Watch?
    /// The reads that started for a row while it was the watched one, by list ID.
    private var reads: [String: Read] = [:]

    public init() {}

    /// The kind word and list ID of a half screen's row, or nil for a row with no list.
    static func kind(_ row: Row?) -> (kind: String, list: String)? {
        switch row {
        case .artist(let id)?: ("artist", id)
        case .playlist(let id)?: ("playlist", id)
        case .album(let id)?: ("album", id)
        default: nil
        }
    }

    /// The covers wait for picks: the panel has nothing new to draw yet, or draws them now.
    var waitsForCovers: Bool { watch?.covers.isEmpty == false }

    /// The selection rested on `row`: a new watch. The one before ends with no line.
    mutating func rest(_ row: Row?, at now: Double) {
        guard let (kind, list) = Self.kind(row) else { watch = nil; return }
        watch = Watch(kind: kind, list: list, restAt: now)
    }

    /// A quiet read of `list` started, with `waiting` other quiet reads still running.
    mutating func readStarted(_ list: String, waiting: Int, at now: Double) {
        guard let watch, watch.list == list else { return }
        reads[list] = Read(kind: watch.kind, start: now, waiting: waiting)
        self.watch?.waiting = waiting
    }

    /// The library's parts of a list's read.
    mutating func library(_ list: String, _ parts: LibraryParts) {
        guard watch?.list == list else { return }
        watch?.library = parts
    }

    /// A quiet read of `list` answered. The late line when the selection left its row.
    mutating func readEnded(_ list: String, selected: Row?, at now: Double) -> String? {
        guard let read = reads.removeValue(forKey: list) else { return nil }
        let ms = Self.ms(now - read.start)
        if Self.kind(selected)?.list != list {
            return "\(read.kind) covers: late for a passed \(read.kind), read \(ms) ms, reads waiting \(read.waiting)"
        }
        if watch?.list == list { watch?.readMs = ms }
        return nil
    }

    /// The panel's covers changed to `covers` (default and large IDs) while `row` is selected.
    mutating func picked(_ covers: Set<String>, row: Row?) {
        guard let watch, Self.kind(row)?.list == watch.list, watch.covers.isEmpty else { return }
        self.watch?.covers = covers
    }

    /// A cover landed in memory, from `source` ("library", "disk" or "network").
    mutating func arrived(_ id: String, source: String) {
        guard let watch, watch.covers.contains(id) else { return }
        self.watch?.sources[id] = source
    }

    /// The panel drew cover `id` from memory. The line when it is the first of the new covers.
    mutating func shown(_ id: String, at now: Double) -> String? {
        guard let watch, watch.covers.contains(id) else { return nil }
        self.watch = nil
        reads = reads.filter { $0.key != watch.list }
        let read = watch.readMs.map { "read \($0) ms" } ?? "read none"
        let lib = watch.library
        let order = lib.map { "order \($0.orderMs) ms" } ?? "order -"
        let running = lib.map { $0.running ? "yes" : "no" } ?? "-"
        let songs = lib.map { "\($0.songs)" } ?? "-"
        return "\(watch.kind) covers: rest -> first cover \(Self.ms(now - watch.restAt)) ms (\(read), \(order), "
            + "library read running \(running), reads waiting \(watch.waiting.map(String.init) ?? "-"), "
            + "cover \(watch.sources[id] ?? "memory")), library \(songs) songs"
    }

    static func ms(_ seconds: Double) -> Int { Int((max(seconds, 0) * 1000).rounded()) }

    /// The source word of a cover load: "library" (Apple Music on the Mac, in memory), "disk" or
    /// "network", from the loader's "from disk" / "from network, N bytes" words.
    public static func source(library: Bool, how: String) -> String {
        library ? "library" : how.hasPrefix("from network") ? "network" : "disk"
    }
}

/// CLA-399 (log only): the one `HalfCoverWatch` of the app. The Store, the cover loader and the
/// Apple Music library write here; the loader adds the line when the panel draws the cover.
/// `watching` is a cheap check for the loader's hot path.
public final class HalfCoverClock: Sendable {
    public static let shared = HalfCoverClock()

    private let watch = Mutex(HalfCoverWatch())
    private let on = Atomic<Bool>(false)
    private let start = ContinuousClock.now

    public init() {}

    /// Seconds on one steady clock, for every caller.
    private var now: Double {
        let d = ContinuousClock.now - start
        return Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
    }

    /// True while a watch has picked covers: the loader then reports arrivals and draws.
    public var watching: Bool { on.load(ordering: .relaxed) }

    private func update<T: Sendable>(_ body: (inout HalfCoverWatch) -> T) -> T {
        watch.withLock { w in
            let result = body(&w)
            on.store(w.waitsForCovers, ordering: .relaxed)
            return result
        }
    }

    func rest(_ row: Row?) { let t = now; update { $0.rest(row, at: t) } }
    func readStarted(_ list: String, waiting: Int) { let t = now; update { $0.readStarted(list, waiting: waiting, at: t) } }
    func readEnded(_ list: String, selected: Row?) -> String? { let t = now; return update { $0.readEnded(list, selected: selected, at: t) } }
    func picked(_ covers: Set<String>, row: Row?) { update { $0.picked(covers, row: row) } }

    /// The library's parts of `list`'s read (Apple Music artists).
    public func library(_ list: String, _ parts: HalfCoverWatch.LibraryParts) { update { $0.library(list, parts) } }

    /// The loader: a cover landed in memory.
    public func arrived(_ id: String, source: String) {
        guard watching else { return }
        update { $0.arrived(id, source: source) }
    }

    /// The loader: a cover was drawn from memory. The play log line, once per rest.
    public func shown(_ id: String) -> String? {
        guard watching else { return nil }
        let t = now
        return update { $0.shown(id, at: t) }
    }
}
