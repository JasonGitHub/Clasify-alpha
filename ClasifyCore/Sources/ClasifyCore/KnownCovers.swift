/// CLA-367: a read with no network gives the songs with no cover ID (Apple Music finds most
/// cover IDs with a catalog read, and that read fails offline). A list read again then would
/// drop the covers that the iPhone still has on disk: Cover Flow and the albums would show
/// empty covers. So a song with no cover ID in a new read keeps the cover ID it had in a list
/// read before. A new cover ID always wins.
///
/// PR 3: only a song whose read could not say its cover (`Track.coverUnknown`) keeps one. A
/// song that a read answered with no cover has none: an older list that names it with no cover
/// ends the search. After the lists, the cover IDs remembered from the last launches
/// (`.coverIDsRemembered`, the iPhone) are the last place to look.
extension AppState {
    /// `tracks`, the new read of list `id`, with known cover IDs for its songs whose cover the
    /// read could not find. Looks only for those songs: first in the list's own last read, then
    /// in the other lists, then the songs from outside the library, then the remembered IDs, and
    /// stops once each one is found. A kept song no longer counts as unknown.
    func keepingKnownCovers(_ tracks: [Track], in id: String) -> [Track] {
        var missing = Set(tracks.lazy.filter { $0.coverID == nil && $0.coverUnknown }.map(\.id))
        guard !missing.isEmpty else { return tracks }
        var known: [String: (cover: String, large: String?)] = [:]
        func look(_ old: [Track]) {
            for t in old where missing.contains(t.id) {
                if let c = t.coverID {
                    known[t.id] = (c, t.largeCoverID)
                } else if t.coverUnknown {
                    continue  // that read could not say either
                }  // else: answered with no cover, so it has none
                missing.remove(t.id)
                if missing.isEmpty { return }
            }
        }
        let own = library.firstIndex { $0.id == id }
        if let own { look(library[own].tracks) }
        for (i, list) in library.enumerated() where i != own && !missing.isEmpty { look(list.tracks) }
        if !missing.isEmpty { look(extraTracks) }
        if !missing.isEmpty {
            let remembered = rememberedCoverIDs
            for song in missing { if let c = remembered.covers(of: song) { known[song] = (c.small, c.large) } }
        }
        guard !known.isEmpty else { return tracks }
        return tracks.map { t in
            guard t.coverID == nil, let k = known[t.id] else { return t }
            var kept = t
            kept.coverID = k.cover
            kept.largeCoverID = k.large
            kept.coverUnknown = false
            return kept
        }
    }

    /// PR 3: the remembered cover IDs came in after some reads: each read song whose cover the
    /// read could not find takes its remembered one. A cover ID a read found is never changed.
    mutating func fillRememberedCovers() {
        let remembered = rememberedCoverIDs
        guard !remembered.table.isEmpty else { return }
        func fill(_ tracks: inout [Track]) {
            guard tracks.contains(where: { $0.coverID == nil && $0.coverUnknown }) else { return }
            for i in tracks.indices where tracks[i].coverID == nil && tracks[i].coverUnknown {
                guard let c = remembered.covers(of: tracks[i].id) else { continue }
                tracks[i].coverID = c.small
                tracks[i].largeCoverID = c.large
                tracks[i].coverUnknown = false
            }
        }
        for i in library.indices { fill(&library[i].tracks) }
        fill(&extraTracks)
    }
}
