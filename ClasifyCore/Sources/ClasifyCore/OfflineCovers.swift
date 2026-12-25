import Foundation

/// Jason 16:40 JST 12-18 (build 128, airplane mode): the main menu showed the notes mark
/// although songs were downloaded. The phone draws that cover at about 1,210 px, so it asks the
/// large cover only (the default 300 px one may not stand in), and the large covers of the
/// downloaded albums were never on disk. So while online, the phone keeps the large cover of
/// each downloaded album on disk (`DiskCoverStore`, Apple Music only, inside its limit), and
/// the main menu shows it sharp with no network. A downloaded song whose large cover never came
/// still shows the notes mark (Jason: no small cover enlarged).
public enum OfflineCovers {
    /// The cover the main menu asks for a track: the default one, or, when the default may not
    /// stand in (the phone), the large one when the track has one. `MainArt` and the disk
    /// fetch both use this, so they always mean the same file.
    public static func mainArtID(_ track: Track, smallStandsIn: Bool) -> String? {
        smallStandsIn ? track.coverID : track.largeCoverID ?? track.coverID
    }

    /// Fetches at the same time at most.
    public static let parallel = 2

    /// What one keep run did.
    public struct Kept: Equatable, Sendable {
        public var onDisk = 0, fetched = 0, failed = 0, bytes = 0
        /// Not fetched: the network stopped being fit (`go`) before their turn.
        public var left = 0
        public init(onDisk: Int = 0, fetched: Int = 0, failed: Int = 0, bytes: Int = 0, left: Int = 0) {
            self.onDisk = onDisk; self.fetched = fetched; self.failed = failed; self.bytes = bytes; self.left = left
        }
    }

    /// Puts each cover that is not on disk yet on disk, from `fetch` (the network), `parallel` at
    /// a time. A cover already there is only marked as used. Bytes that `valid` refuses are not
    /// kept. Only Apple Music covers (`CoverDisk.keeps`). Nothing goes to memory. Before each
    /// batch `go` says whether the network is still fit (Codex on #1029: Low Data Mode can come
    /// during a run); when not, the rest is left (`Kept.left`) for the next run.
    public static func keep(
        _ ids: [String], disk: any CoverStore, parallel: Int = Self.parallel,
        go: @escaping @Sendable () async -> Bool = { true },
        fetch: @escaping @Sendable (String) async -> Data?, valid: @escaping @Sendable (Data) -> Bool
    ) async -> Kept {
        var kept = Kept()
        await disk.protect(Set(ids))  // #1355: these go last when the store trims
        var missing: [String] = []
        var seen: Set<String> = []
        for id in ids where CoverDisk.keeps(id) && seen.insert(id).inserted {
            if await disk.has(id) { kept.onDisk += 1 } else { missing.append(id) }
        }
        var start = 0
        while start < missing.count {
            guard await go() else {
                kept.left = missing.count - start
                break
            }
            let part = missing[start..<min(start + max(parallel, 1), missing.count)]
            start += part.count
            let got = await withTaskGroup(of: Data?.self) { group in
                for id in part {
                    group.addTask {
                        guard let data = await fetch(id), valid(data) else { return nil }
                        await disk.store(data, for: id)
                        return data
                    }
                }
                var all: [Data?] = []
                for await data in group { all.append(data) }
                return all
            }
            for data in got {
                if let data { kept.fetched += 1; kept.bytes += data.count } else { kept.failed += 1 }
            }
        }
        return kept
    }

    /// "offline covers: downloaded albums 2, playlists 1, covers 6 (strip 3), on disk 0, fetched 6,
    /// failed 0, 0.4 MB", and ", left 5" when the network stopped being fit during the run.
    /// #1355: the covers are the large ones and the strip's (300 px) ones.
    public static func line(albums: Int, playlists: Int, covers: Int, strip: Int, kept: Kept) -> String {
        "offline covers: downloaded albums \(albums), playlists \(playlists), covers \(covers) (strip \(strip)), on disk \(kept.onDisk), "
            + "fetched \(kept.fetched), failed \(kept.failed), " + String(format: "%.1f MB", Double(kept.bytes) / 1_000_000)
            + (kept.left > 0 ? ", left \(kept.left)" : "")
    }

    /// Build 185 (log only): the keep line only when a run fetched, failed or left something, or
    /// its numbers differ from the last line written (the log had 9 equal lines in 28 s).
    public struct LineGate: Sendable {
        private var last: String?
        public init() {}
        public mutating func line(albums: Int, playlists: Int, covers: Int, strip: Int, kept: Kept) -> String? {
            let line = OfflineCovers.line(albums: albums, playlists: playlists, covers: covers, strip: strip, kept: kept)
            guard kept.fetched > 0 || kept.failed > 0 || kept.left > 0 || line != last else { return nil }
            last = line
            return line
        }
    }

    /// "main art: empty, covers 1, asked large 1 default 0, in memory 0, on disk 0, loading 0,
    /// network no": the main menu shows the notes mark. Numbers and fixed words only.
    public static func emptyLine(covers: Int, large: Int, memory: Int, disk: Int, loading: Int, network: Bool?) -> String {
        let net = network.map { $0 ? "yes" : "no" } ?? "unknown"
        return "main art: empty, covers \(covers), asked large \(large) default \(covers - large), in memory \(memory), "
            + "on disk \(disk), loading \(loading), network \(net)"
    }
}

extension OfflineCovers {
    /// What the reads gave so far, in two numbers, so the phone can check it on each state
    /// change for no cost: `AppState.albumListsGeneration` (changes with each change of the
    /// library, also a read again that only brings covers, Codex on #1036) and the lists read.
    public struct ReadKey: Equatable, Sendable {
        public var generation: Int, read: Int
        /// #1355 (Codex on set #1357): the downloaded set's changes (`PhoneOffline.downloadedGeneration`).
        public var downloaded = 0
    }

    /// Codex on set 130 (#1034): a playlist or library read that lands after the downloaded
    /// read, or during a run, brings covers the last run did not have. True when the reads
    /// changed since the last run started; false before the first run (the downloaded read
    /// starts that one).
    public static func rearm(ranWith: ReadKey?, now: ReadKey) -> Bool {
        guard let ranWith else { return false }
        return ranWith != now
    }
}

/// The covers to keep on disk for the downloaded music, with the counts for the log line.
public struct DownloadedArt: Equatable, Sendable {
    public var ids: [String]
    public var albums: Int, playlists: Int
    /// #1355: of `ids`, the strip's (300 px) covers.
    public var strip = 0
}

extension AppState {
    /// The reads so far (`OfflineCovers.ReadKey`): two numbers, no pass over the lists.
    public var offlineCoversReadKey: OfflineCovers.ReadKey {
        OfflineCovers.ReadKey(generation: albumListsGeneration, read: loadedTracks.count,
                              downloaded: offlineBox.value.downloadedGeneration)
    }

    /// The covers that the phone's main menu asks (`OfflineCovers.mainArtID`, large) for the
    /// downloaded music, offline or not: the playing song, one per downloaded album and each
    /// playlist that Cover Flow shows offline (the default rows' pool, `artPool`), and the
    /// downloaded songs of the playlists read (the Playlists row). #1355 (Jason 16:27 JST 12-25):
    /// and the default (300 px) cover of each item of that pool, which the album strip draws
    /// beyond `coverFlowLargeNear` of the middle (the pool's song is the strip's cover song).
    /// Apple Music covers only. Empty before a downloaded read, and off the phone.
    public var downloadedArt: DownloadedArt {
        guard features.offlineMode, let set = downloaded else { return DownloadedArt(ids: [], albums: 0, playlists: 0) }
        let shown = coverFlowPlaylistsShown ? library.filter {
            !Playlist.isHidden($0.id) && (set.playlists.contains($0.id)
                || (loadedTracks.contains($0.id) && tracks(in: $0.id).contains(where: set.has)))
        } : []
        let pool = makeArtPool(offline: set, playlists: shown)
        let songs = library.filter { !Playlist.isHidden($0.id) && loadedTracks.contains($0.id) }
            .flatMap(\.tracks).filter(set.has)
        let playing = current.flatMap { track($0) }.map { [$0] } ?? []
        var ids: [String] = []
        var seen: Set<String> = []
        for track in playing + pool + songs {
            guard let id = OfflineCovers.mainArtID(track, smallStandsIn: false), CoverDisk.keeps(id),
                  seen.insert(id).inserted else { continue }
            ids.append(id)
        }
        // Codex on set #1357: the covers the strip draws for these albums and playlists
        // (`albumCovers`, `albumLargeCovers`: the album's first song with a cover, downloaded
        // or not), else the pool song's own.
        let small = albumCovers, large = albumLargeCovers
        var strip = 0
        for track in pool {
            let key = track.album?.id ?? track.id
            for id in [small[key] ?? track.coverID, large[key] ?? track.largeCoverID].compactMap({ $0 })
            where CoverDisk.keeps(id) && seen.insert(id).inserted {
                ids.append(id)
                strip += 1
            }
        }
        let playlists = Set(shown.map(\.id))
        return DownloadedArt(ids: ids, albums: pool.filter { !playlists.contains($0.id) }.count,
                             playlists: pool.filter { playlists.contains($0.id) }.count, strip: strip)
    }
}
