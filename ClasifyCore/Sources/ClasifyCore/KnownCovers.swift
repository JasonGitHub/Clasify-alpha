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
    func keepingKnownCovers(_ read: [Track], in id: String) -> [Track] {
        // #1425: the whole list came before its names (`CoverReads.Answers.full`).
        let tracks = loadedTracks.contains(id) ? read : coverReads.answers[id]?.full ?? read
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
        // #1425: a part of the first read's covers that came before its names.
        for song in missing { if let c = coverReads.landed(song) { known[song] = (c.small, c.large); missing.remove(song) } }
        let none = coverReads.answers.values.reduce(into: Set<String>()) { $0.formUnion(missing.intersection($1.none)) }
        missing.subtract(none)
        if !missing.isEmpty {
            let remembered = rememberedCoverIDs
            for song in missing { if let c = remembered.covers(of: song) { known[song] = (c.small, c.large) } }
        }
        guard !known.isEmpty || !none.isEmpty else { return tracks }
        return tracks.map { t in
            guard t.coverID == nil else { return t }
            var kept = t
            guard let k = known[t.id] else {
                if none.contains(t.id) { kept.coverUnknown = false }
                return kept
            }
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
        fillUnknownCovers { remembered.covers(of: $0) }
    }

    /// Each read song whose cover is not known takes the one that `cover` gives it, by song ID; one
    /// in `none` has no cover. `overOwn` (#1453, this launch's answer): a song with an own cover,
    /// remembered from the last launches, takes the answer too. Nothing else of a song changes. The lists are written once: each
    /// write makes the album lists again (`AlbumListCache`).
    mutating func fillUnknownCovers(none: Set<String> = [], overOwn: Bool = false, _ cover: (String) -> (small: String, large: String?)?) {
        func filled(_ tracks: [Track]) -> [Track]? {
            var out = tracks, changed = false
            for i in out.indices {
                let own = overOwn && out[i].coverID.map(LibraryCover.isOne) == true
                guard own || (out[i].coverID == nil && out[i].coverUnknown) else { continue }
                if let c = cover(out[i].id) {
                    if own && out[i].coverID == c.small { continue }
                    out[i].coverID = c.small
                    out[i].largeCoverID = c.large
                } else if !none.contains(out[i].id) {
                    continue
                } else {
                    (out[i].coverID, out[i].largeCoverID) = (nil, nil)
                }
                out[i].coverUnknown = false
                changed = true
            }
            return changed ? out : nil
        }
        var lists = library, changed = false
        for i in lists.indices {
            if let tracks = filled(lists[i].tracks) { lists[i].tracks = tracks; changed = true }
        }
        if changed { library = lists }
        if let tracks = filled(extraTracks) { extraTracks = tracks }
    }
}
