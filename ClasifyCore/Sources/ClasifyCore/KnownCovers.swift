/// CLA-367: a read with no network gives the songs with no cover ID (Apple Music finds most
/// cover IDs with a catalog read, and that read fails offline). A list read again then would
/// drop the covers that the iPhone still has on disk: Cover Flow and the albums would show
/// empty covers. So a song with no cover ID in a new read keeps the cover ID it had in any
/// list read before. A new cover ID always wins.
extension AppState {
    func keepingKnownCovers(_ tracks: [Track]) -> [Track] {
        guard tracks.contains(where: { $0.coverID == nil }) else { return tracks }
        var known: [String: (cover: String, large: String?)] = [:]
        for t in extraTracks { if let c = t.coverID { known[t.id] = (c, t.largeCoverID) } }
        for list in library {
            for t in list.tracks { if let c = t.coverID { known[t.id] = (c, t.largeCoverID) } }
        }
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
