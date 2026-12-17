/// CLA-367: a read with no network gives the songs with no cover ID (Apple Music finds most
/// cover IDs with a catalog read, and that read fails offline). A list read again then would
/// drop the covers that the iPhone still has on disk: Cover Flow and the albums would show
/// empty covers. So a song with no cover ID in a new read keeps the cover ID it had in a list
/// read before. A new cover ID always wins.
///
/// In this session a read's nil can also be true (a song with no cover online); keeping the
/// old ID then is harmless, as that cover still shows. PR 3 (stored IDs) tells the two apart.
extension AppState {
    /// `tracks`, the new read of list `id`, with known cover IDs for its songs that have none.
    /// Looks only for the songs with none: first in the list's own last read, then in the other
    /// lists, and stops once each one is found.
    func keepingKnownCovers(_ tracks: [Track], in id: String) -> [Track] {
        var missing = Set(tracks.lazy.filter { $0.coverID == nil }.map(\.id))
        guard !missing.isEmpty else { return tracks }
        var known: [String: (cover: String, large: String?)] = [:]
        func look(_ old: [Track]) {
            for t in old where missing.contains(t.id) {
                guard let c = t.coverID else { continue }
                known[t.id] = (c, t.largeCoverID)
                missing.remove(t.id)
                if missing.isEmpty { return }
            }
        }
        let own = library.firstIndex { $0.id == id }
        if let own { look(library[own].tracks) }
        for (i, list) in library.enumerated() where i != own && !missing.isEmpty { look(list.tracks) }
        if !missing.isEmpty { look(extraTracks) }
        guard !known.isEmpty else { return tracks }
        return tracks.map { t in
            guard t.coverID == nil, let k = known[t.id] else { return t }
            var kept = t
            kept.coverID = k.cover
            kept.largeCoverID = k.large
            return kept
        }
    }
}
