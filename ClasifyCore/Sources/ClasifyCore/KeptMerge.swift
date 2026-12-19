/// Song-start stall (build 139): a value built from other reads, kept until one of those reads
/// is forgotten (`bump()`). The player's merged All list (`AppleMusicReads.allSongs`) was built
/// again on the main actor for every play from an outside artist (~70-90 ms, during the push).
/// Now it is built once per generation. The first ask in a generation builds; asks at once
/// wait for that same build. A bump starts a new generation: a build that runs then still ends
/// for those that wait for it, but it is not kept, so the next ask builds from the new reads.
/// A failed build leaves and throws its error. Memory only.
@MainActor
public final class KeptMerge<Value: Sendable> {
    /// The generation that a build started now belongs to.
    public private(set) var generation = 0
    private var kept: (generation: Int, build: Task<Value, any Error>)?

    public nonisolated init() {}

    /// The kept or running build of this generation (`kept` true), or else a new one. A value
    /// for which `keep` says no (a part of it could not be read) goes to those that wait for it,
    /// but is not kept, so the next ask builds again (Codex on #1063).
    public func value(keep: @escaping @MainActor (Value) -> Bool = { _ in true },
                      build: @escaping @MainActor () async throws -> Value) async throws -> (value: Value, kept: Bool) {
        let task: Task<Value, any Error>
        let wasKept: Bool
        if let kept, kept.generation == generation {
            (task, wasKept) = (kept.build, true)
        } else {
            task = Task { try await build() }
            kept = (generation, task)
            wasKept = false
        }
        do {
            let value = try await task.value
            if !keep(value), kept?.build == task { kept = nil }
            return (value, wasKept)
        } catch {
            if kept?.build == task { kept = nil }
            throw error
        }
    }

    /// A read that the value came from was forgotten: the next ask builds again.
    public func bump() {
        generation += 1
        kept = nil
    }
}

/// Song-start stall: the pure parts of the merged All list, out of the MusicKit code.
public enum MergedSongs {
    /// The library's songs as they are, then each read playlist's songs that came before in no
    /// list, by ID. A playlist that could not be read (nil) is left out.
    public static func merge<Song>(library: [Song], playlists: [[Song]?], id: (Song) -> String) -> [Song] {
        var all = library
        var seen = Set(library.map(id))
        for songs in playlists.compactMap({ $0 }) {
            for song in songs where seen.insert(id(song)).inserted { all.append(song) }
        }
        return all
    }

    /// The places of `keys` in `Track.titleOrder`.
    public static func titleOrder(_ keys: [Track]) -> [Int] {
        Track.titleOrder(placed(keys)).compactMap { Int($0.id) }
    }

    /// The keys with their place as ID, so an order gives places back.
    static func placed(_ keys: [Track]) -> [Track] {
        keys.enumerated().map { place, key in
            var key = key
            key.id = String(place)
            return key
        }
    }
}

/// Song-start stall: the songs of an outside artist (CLA-250 step E) in the kept merged list.
public enum OutsideArtistPick {
    /// The places in `keys` of the songs of outside artist `name` (its artist or album artist),
    /// in `Track.artistOrder`.
    public static func pick(name: String, keys: [Track]) -> [Int] {
        let mine = MergedSongs.placed(keys).filter {
            Playlist.isOutsideArtist(name, $0.artist) || Playlist.isOutsideArtist(name, $0.album?.artist)
        }
        return Track.artistOrder(mine).compactMap { Int($0.id) }
    }
}
