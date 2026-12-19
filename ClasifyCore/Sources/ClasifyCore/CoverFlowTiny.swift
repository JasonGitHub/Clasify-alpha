/// CLA-308 part 1 (Jason "Yes" 19:40 JST 12-17, mock A; spec design-review/iphone-cx/fast-spin):
/// a small copy of every Cover Flow cover, kept in memory on the phone and drawn whenever the real
/// cover is not in memory, so a cover on screen shows a picture in flight and at the stop. The
/// copies are made in the background from the cover files on disk, and from each cover that loads.
/// Tiny on disk (Jason decided 2026-12-19 15:34 JST): they are also kept in one file in Caches
/// (`TinyCoverPack`), read at launch. The rules here are plain values, so they test on Linux.
public enum CoverFlowTiny {
    /// Codex on #983: changes when the Cover Flow list changes, also when only its covers do (a
    /// reread that brings missing covers keeps the album count). Order-free, so equal lists give
    /// equal values in every launch's dictionary order.
    public static func signature(count: Int, small: [String: String], large: [String: String]) -> Int {
        var h = Hasher()
        h.combine(count)
        h.combine(small.count)
        h.combine(large.count)
        var sum = 0
        for (album, cover) in small { sum &+= album.hashValue &* 31 &+ cover.hashValue }
        for (album, cover) in large { sum &+= album.hashValue &* 17 &+ cover.hashValue }
        h.combine(sum)
        return h.finalize()
    }

    /// The copy's longer side in pixels (Jason's mock A; plan-2 measured 96 and 128). One constant.
    public static let side = 128

    /// One Cover Flow item's copy: its key (the cover ID the copy is kept under: the small cover,
    /// else the large one) and the files to make it from, best first (small, then large).
    public struct Item: Equatable, Sendable {
        public let key: String
        public let sources: [String]
        public init(key: String, sources: [String]) {
            self.key = key
            self.sources = sources
        }
    }

    /// The key a copy is kept under for an item with these cover IDs: the small cover, else the
    /// large one; nil with neither (the item keeps today's notes square).
    public static func key(small: String?, large: String?) -> String? { small ?? large }

    /// `state`'s Cover Flow items that have a cover, one per key, the ones nearest the selected
    /// item first (the strip shows there first), then outward, the earlier one first at a tie.
    public static func items(in state: AppState) -> [Item] {
        let small = state.albumCovers, large = state.albumLargeCovers
        var seen: Set<String> = []
        var items: [(Int, Item)] = []
        for (index, album) in state.coverFlowAlbums.enumerated() {
            let s = small[album.id], l = large[album.id]
            guard let key = key(small: s, large: l), seen.insert(key).inserted else { continue }
            items.append((index, Item(key: key, sources: [s, l].compactMap { $0 })))
        }
        let sel = state.stack.last { $0.screen == .coverFlow }?.sel ?? 0
        return items.sorted { a, b in
            let da = abs(a.0 - sel), db = abs(b.0 - sel)
            return da < db || (da == db && a.0 < b.0)
        }.map(\.1)
    }
}

extension CoverFlowTiny {
    /// When the phone builds the small copies (CTO review of #983). A build starts once the Cover
    /// Flow item count has held still for `hold` seconds, and again when the count changes and
    /// holds. A memory warning drops them; there is no rebuild by timer after it, so a build can
    /// never bring the warning back in a loop: they are built again at most once, at the next
    /// Cover Flow visit or app activation. A second warning in the same launch turns them off
    /// until the next launch.
    public struct Builds: Equatable, Sendable {
        /// Seconds the Cover Flow item count must hold still (the outside albums come in after
        /// the playlists).
        public static let hold = 10.0
        /// The play-log line when a second warning turns the copies off.
        public static let offLine = "cover flow: second memory warning, small copies off until the next launch"

        public private(set) var warnings = 0
        /// A warning dropped the copies; the next visit or activation lets one build run.
        public private(set) var waitsForVisit = false
        var builtFor: Int?
        var count = -1
        var since = -Double.infinity

        public init() {}

        /// Off until the next launch (two warnings).
        public var off: Bool { warnings >= 2 }
        /// Copies may be made now (also from covers that load).
        public var on: Bool { !off && !waitsForVisit }

        /// Each tick, with a value that changes when the Cover Flow list or its covers change
        /// (`signature`), and whether a build still runs. True: start a build now (for the items
        /// that have no copy).
        public mutating func tick(count: Int, now: Double, building: Bool) -> Bool {
            if count != self.count {
                self.count = count
                since = now
            }
            guard on, !building, builtFor != count, now - since >= Self.hold else { return false }
            builtFor = count
            return true
        }

        /// Cover Flow opened, or the app became active.
        public mutating func visit() {
            guard waitsForVisit else { return }
            waitsForVisit = false
            since = -.infinity  // the count held all along: build at the next tick
        }

        /// iOS warned that memory runs low and the copies went. The play-log line to write, if any.
        public mutating func memoryWarning() -> String? {
            warnings += 1
            builtFor = nil
            if off { return Self.offLine }
            waitsForVisit = true
            return nil
        }
    }
}
