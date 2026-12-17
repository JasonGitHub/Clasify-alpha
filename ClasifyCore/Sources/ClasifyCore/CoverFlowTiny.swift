/// CLA-308 part 1 (Jason "Yes" 19:40 JST 12-17, mock A; spec design-review/iphone-cx/fast-spin):
/// a small copy of every Cover Flow cover, kept in memory on the phone and drawn whenever the real
/// cover is not in memory, so a cover on screen shows a picture in flight and at the stop. The
/// copies are made in the background from the cover files on disk, and from each cover that loads.
/// Nothing new goes to disk. The rules here are plain values, so they test on Linux.
public enum CoverFlowTiny {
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
