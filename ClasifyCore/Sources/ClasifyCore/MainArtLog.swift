import Foundation

/// CLA-334 (log only; Jason 13:56 JST 12-15: "I think I'm still seeing some album cover too
/// often on open, can you log some stats?"): play log lines about the main menu's cover sets
/// from `artPool` (CLA-303). Once per launch, when the first set from the pool shows: how long
/// after the launch, how big the pool was by part, and how long the last session's remembered
/// set (CLA-202) showed before it. For each set: the covers' positions in the pool, from 1.
/// Counts and positions only, no names or IDs. In memory only, as the play log.
struct MainArtLog: Sendable {
    /// The pool's size by part (`AppState.artPool`): library albums, outside albums (the All
    /// list, CLA-250) and playlists that Cover Flow shows.
    struct Parts: Equatable, Sendable {
        var library = 0, outside = 0, playlists = 0
        var total: Int { library + outside + playlists }
    }

    /// The store's clock at its first action: the launch.
    private var started: Double?
    /// When the remembered covers first showed, or nil.
    private var rememberedAt: Double?
    /// The sets from the pool that showed in this launch.
    private var sets = 0
    /// The covers of the last set written, so a set that shows again writes nothing.
    private var lastSet: [String] = []

    /// The lines for one action, from the state before it to the state after it.
    mutating func lines(from before: AppState, to after: AppState, now: Double) -> [String] {
        if started == nil { started = now }
        if rememberedAt == nil, before.mainArt.isEmpty, !after.mainArt.isEmpty, !after.rememberedArt.isEmpty {
            rememberedAt = now
        }
        // A set from the pool: `refreshArt` and `renewArt` mark it with `artPicked`.
        guard after.artPicked != nil, after.artPicked != before.artPicked || after.mainArt != before.mainArt else { return [] }
        let covers = after.mainArt.compactMap(\.coverID)
        guard covers != lastSet else { return [] }
        lastSet = covers
        sets += 1
        let pool = after.artPool.compactMap(\.coverID)
        var index: [String: Int] = [:]
        for (i, cover) in pool.enumerated() where index[cover] == nil { index[cover] = i + 1 }
        var out: [String] = []
        if sets == 1 {
            out.append(Self.openLine(seconds: now - (started ?? now), parts: Self.parts(after),
                                     remembered: rememberedAt.map { now - $0 }))
        }
        out.append(Self.setLine(number: sets, positions: covers.map { index[$0] }, pool: pool.count))
        return out
    }

    /// The pool's parts: a playlist's cover track has the playlist's ID; a library album's
    /// track is a song of `albumsList`; the rest are outside albums.
    static func parts(_ s: AppState) -> Parts {
        let playlists = Set(s.coverFlowPlaylists.map(\.id))
        let library = Set(s.tracks(in: s.albumsList).map(\.id))
        var parts = Parts()
        for track in s.artPool {
            if playlists.contains(track.id) { parts.playlists += 1 }
            else if library.contains(track.id) { parts.library += 1 }
            else { parts.outside += 1 }
        }
        return parts
    }

    /// "main art: first set 3.4 s after launch, pool 412 (library 380, outside 20, playlists 12),
    /// remembered set shown 2.9 s"
    static func openLine(seconds: Double, parts: Parts, remembered: Double?) -> String {
        "main art: first set \(tenths(seconds)) s after launch, pool \(parts.total) "
            + "(library \(parts.library), outside \(parts.outside), playlists \(parts.playlists)), "
            + (remembered.map { "remembered set shown \(tenths($0)) s" } ?? "no remembered set")
    }

    /// "main art: set 2, pool positions 17 203 - 1 of 412": "-" for a cover not in the pool.
    static func setLine(number: Int, positions: [Int?], pool: Int) -> String {
        "main art: set \(number), pool positions "
            + positions.map { $0.map(String.init) ?? "-" }.joined(separator: " ") + " of \(pool)"
    }

    private static func tenths(_ seconds: Double) -> String { String(format: "%.1f", max(seconds, 0)) }
}
