import Foundation

/// CLA-365 (Jason "ok approved, build this" 01:57 JST 12-18; spec offline-mode-build-spec.md):
/// what this iPhone holds downloaded, from the app's downloaded-only library read. Store IDs as
/// the tracks and rows carry them. A downloaded song is here by its library ID and, when it has
/// one, by its catalog ID too: a playlist row can carry the catalog ID (CLA-365 plan s.1).
public struct DownloadedSet: Equatable, Sendable {
    /// Track IDs (`Track.id`) of the downloaded songs.
    public var songs: Set<String>
    /// Playlist IDs (`Playlist.id`) of the playlists with a downloaded song.
    public var playlists: Set<String>
    /// Artist IDs (`Playlist.id` of an artist row) with a downloaded song.
    public var artists: Set<String>
    /// The artist names of the downloaded songs, folded (`fold`): an artist row shows by its name
    /// too, when its ID is not in `artists`.
    public var artistNames: Set<String>

    public init(songs: Set<String>, playlists: Set<String> = [], artists: Set<String> = [], artistNames: Set<String> = []) {
        self.songs = songs; self.playlists = playlists; self.artists = artists
        self.artistNames = Set(artistNames.map(Self.fold))
    }

    public func has(_ track: Track) -> Bool { songs.contains(track.id) }

    /// CLA-365 PR B: offline, the rows of a list that the player queues: the downloaded songs
    /// (by their ID or their catalog ID, as a playlist row can carry either) and the picked song,
    /// in list order. #1286 (Codex on #1153): the picked song by one row only, the one the load
    /// starts from (the first with its ID, else its catalog ID): its other rows stay out when
    /// they are not downloaded.
    public func queueRows(_ rows: [(id: String, catalog: String?)], picked: String) -> [Int] {
        let row = rows.firstIndex { $0.id == picked } ?? rows.firstIndex { $0.catalog.map { Self.songPrefix + $0 } == picked }
        return queueRows(rows, keeping: row)
    }

    /// The downloaded rows and row `keeping` (the song that plays), in list order.
    func queueRows(_ rows: [(id: String, catalog: String?)], keeping: Int?) -> [Int] {
        rows.indices.filter { i in
            let catalog = rows[i].catalog.map { Self.songPrefix + $0 }
            return i == keeping || songs.contains(rows[i].id) || catalog.map(songs.contains) == true
        }
    }
    /// CLA-396: a queue that started online, filtered in place when the phone goes offline (or
    /// its downloaded set comes or changes while offline). From the whole list's rows, the
    /// queue's order (rows of the list) and the playing row: the rows kept, in list order (the
    /// downloaded ones and the playing one), and the new order over them, playing song first, then
    /// the downloaded songs after it in the same order; with Repeat All the ones before it follow.
    /// The playing song is always kept, so its entry is never removed or started again.
    public func offlineQueue(_ rows: [(id: String, catalog: String?)], order: [Int], playing: Int, repeatAll: Bool) -> OfflineQueue {
        let rows = queueRows(rows, keeping: playing)  // #1286: by its row, not its ID
        var new: [Int: Int] = [:]  // a whole-list row -> its row in the new list
        for (i, row) in rows.enumerated() { new[row] = i }
        let at = order.firstIndex(of: playing)
        let after = at.map { Array(order[($0 + 1)...]) } ?? order
        let before = repeatAll ? at.map { Array(order[..<$0]) } ?? [] : []
        let first = new[playing] ?? 0
        let next = (after + before).compactMap { $0 == playing ? nil : new[$0] }
        return OfflineQueue(rows: rows, order: [first] + next, first: first)
    }

    /// CLA-396 (Codex on #1152): the queue's order now (after a Shuffle or Repeat change, or a
    /// requeue), as rows of the load's whole list, for `offlineQueue`. `order` is over the
    /// queue's list, whose row i is whole-list row `rows[i]` (by row, not by song ID: a list can
    /// hold a song twice). The whole rows the queue left out (not downloaded when it was
    /// filtered) follow in their `previous` order, so a later downloaded set can still bring them in.
    public static func wholeOrder(_ order: [Int], rows: [Int], previous: [Int]) -> [Int] {
        let mapped = order.compactMap { rows.indices.contains($0) ? rows[$0] : nil }
        let seen = Set(mapped)
        return mapped + previous.filter { !seen.contains($0) }
    }

    /// The store ID prefix of an Apple Music song (as `AppleMusicID.song`).
    static let songPrefix = "applemusic:song:"

    /// A name with no case and no accents, for `artistNames`.
    public static func fold(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}

/// CLA-396: the player's queue after the offline filter (`DownloadedSet.offlineQueue`).
public struct OfflineQueue: Equatable, Sendable {
    /// The rows of the whole list that stay, in list order: the player's new list.
    public var rows: [Int]
    /// The order over the new list (its rows), the playing song first.
    public var order: [Int]
    /// The playing song's row in the new list.
    public var first: Int
}

/// CLA-365: the phone's offline state, on the heap (`AppState.offlineBox`). The Mac's own
/// offline (`AppState.offline`: it pauses, blocks Play and every read) is never set on the phone.
struct PhoneOffline: Equatable, Sendable {
    /// The Settings row "Offline Mode" (saved).
    var setting = false
    /// The network has been gone for `AppState.offlineWait` seconds (spec s.1).
    var noNetwork = false
    /// The last network path (`.networkPath`): true satisfied, false not; nil none yet. And when it came.
    var path: Bool?
    var pathAt = 0.0
    /// A network that held `offlineWait` seconds was seen, so a loss is a change the person
    /// sees a toast for. Not at an open with no network (CTO Q3: no toast then).
    var hadNetwork = false
    /// The last downloaded-only read that worked; nil before one (no filter, CTO Q1).
    var downloaded: DownloadedSet?
    /// #1355 (Codex on set #1357): goes up each time a read changes `downloaded`.
    var downloadedGeneration = 0
    /// CLA-365 PR B (Codex on #1004): goes up at each sign-out (an account change too), so a
    /// downloaded read that started before it is dropped.
    var session = 0
    /// The top list frame that loads with no network path, and since when (the 10 s limit,
    /// spec s.5). CTO on #1000 (Q8): the clock runs only while the path is not satisfied, so a
    /// big library's long first read with a good network is never cut.
    var loading: LoadClock?
    /// The frame that the 10 s limit turned into "Can’t reach": its read's late answer still
    /// fills it (CTO Q8).
    var cut: LoadClock?

    /// The downloaded set the lists filter by now, or nil.
    var filter: DownloadedSet? { setting || noNetwork ? downloaded : nil }
}

/// CLA-365: the frame whose load runs, by its place in the stack and its token, and its start.
struct LoadClock: Equatable, Sendable {
    var depth: Int, token: Int, since: Double
}

extension AppState {
    /// CLA-365 spec s.1: a change of the network counts after it held this long, both ways.
    public static let offlineWait = 3.0
    /// CLA-365 spec s.5: a list loads this long at most, then "Can’t reach" shows.
    public static let loadLimit = 10.0

    /// CLA-365: the Settings row "Offline Mode".
    public var offlineSetting: Bool {
        get { offlineBox.value.setting }
        set { offlineBox.value.setting = newValue }
    }
    /// CLA-365: offline by the setting or by itself (the title bar mark). The phone only.
    public var isOffline: Bool { features.offlineMode && (offlineBox.value.setting || offlineBox.value.noNetwork) }
    /// CLA-365: the lists show downloaded music only: offline, and the downloaded set is known.
    public var downloadedOnly: Bool { features.offlineMode && offlineBox.value.filter != nil }
    /// CLA-365: the last downloaded-only read's set, nil before one.
    public var downloaded: DownloadedSet? { offlineBox.value.downloaded }
    /// CLA-365 PR B: the account session a downloaded read belongs to (`PhoneOffline.session`).
    public var offlineSession: Int { offlineBox.value.session }

    /// CLA-365: a network change has held `offlineWait`, or a list has loaded `loadLimit`.
    func offlineDue(at now: Double) -> Bool {
        guard features.offlineMode else { return false }
        let o = offlineBox.value
        if let path = o.path, now - o.pathAt >= Self.offlineWait {
            if path ? (o.noNetwork || !o.hadNetwork) : !o.noNetwork { return true }
        }
        if let load = o.loading, now - load.since >= Self.loadLimit { return true }
        if innerReadCut(at: now) || innerSongsCut(at: now) { return true }  // #1170: the inner display's reads
        return false
    }

    /// #1170 (Codex on #1181): the inner display's albums read, with no network, past `loadLimit`.
    /// As the front's clock (CTO Q8), it counts from the later of the read's start and the loss
    /// of the network path, so time spent reading online does not count.
    func innerReadCut(at now: Double) -> Bool {
        guard let load = inner.load, !load.failed else { return false }
        return innerCut(since: load.since, at: now)
    }
    /// The same for an entry's songs read (`inner.songs`).
    func innerSongsCut(at now: Double) -> Bool {
        guard let read = inner.songs, !read.failed else { return false }
        return innerCut(since: read.since, at: now)
    }
    private func innerCut(since: Double, at now: Double) -> Bool {
        let o = offlineBox.value
        guard features.offlineMode, o.path == false else { return false }
        return now - max(since, o.pathAt) >= Self.loadLimit
    }

    /// CLA-365: whether this list row shows offline. Songs, albums and Cover Flow follow the
    /// songs (`tracks(in:)`); artists and playlists have rows of their own.
    func showsOffline(artist: Playlist) -> Bool {
        guard let set = offlineBox.value.filter, features.offlineMode else { return true }
        if set.artists.contains(artist.id) || set.artistNames.contains(DownloadedSet.fold(artist.name)) { return true }
        // An artist read before, or one that only playlist songs have: by its songs.
        return (loadedTracks.contains(artist.id) || Playlist.outsideArtistName(artist.id) != nil) && !tracks(in: artist.id).isEmpty
    }
    func showsOffline(playlist id: String) -> Bool {
        guard let set = offlineBox.value.filter, features.offlineMode else { return true }
        if set.playlists.contains(id) { return true }
        // A playlist read before: by its songs (MusicKit's downloaded playlists can miss one).
        return loadedTracks.contains(id) && !tracks(in: id).isEmpty
    }
}

extension ReducerRun {
    /// CLA-365 toast: the network came back by itself.
    var backOnline: String { "You’re back online" }

    /// `.networkPath` and `.downloadedRead`.
    @inline(never) mutating func applyOffline() {
        guard s.features.offlineMode else { return }
        switch action {
        case .networkPath(let ok):
            guard s.offlineBox.value.path != ok else { return }
            s.offlineBox.value.path = ok
            s.offlineBox.value.pathAt = now
        case .downloadedRead(let set):
            // A read that failed keeps the last set (or none): no guess filter.
            if let set, set != s.offlineBox.value.downloaded {
                s.offlineBox.value.downloaded = set
                s.offlineBox.value.downloadedGeneration += 1  // #1355: the phone marks the new covers
            }
        default: break
        }
    }

    /// On `.tick`: the 3 s rule both ways, with its toasts; the 10 s load limit.
    mutating func offlineTick() {
        guard s.features.offlineMode else { return }
        if s.innerReadCut(at: now) { s.inner.load?.failed = true; s.inner.load?.cut = true }  // #1170: Can't Reach, Try Again
        if s.innerSongsCut(at: now) { s.inner.songs?.failed = true; s.inner.songs?.cut = true }  // its page: Can't Reach
        let o = s.offlineBox.value
        if let path = o.path, now - o.pathAt >= AppState.offlineWait {
            if path {
                if !o.hadNetwork { s.offlineBox.value.hadNetwork = true }
                if o.noNetwork {
                    s.offlineBox.value.noNetwork = false
                    if !o.setting { toast(backOnline) }  // spec s.4: no toast while Offline Mode is On
                }
            } else if !o.noNetwork {
                s.offlineBox.value.noNetwork = true
                if !o.setting && o.hadNetwork { toast(offlineStart) }
            }
        }
        if let load = s.offlineBox.value.loading, now - load.since >= AppState.loadLimit {
            s.offlineBox.value.loading = nil
            // Spec s.5: loading shapes 10 s at most, then "Can’t reach" (the error look; Center
            // tries again, MENU goes back, as built). A late answer is dropped, as for any error.
            if s.stack.count == load.depth, top.token == load.token, top.loading {
                top.loading = false
                top.error = true
                s.offlineBox.value.cut = load
            }
        }
    }

    /// After each action: an open list that the offline filter changed keeps its selected item
    /// when it is still there, else goes to the top (spec s.5); the load clock follows the top frame.
    mutating func offlineAfter(_ before: Heap<PhoneOffline>) {
        guard s.features.offlineMode else { return }
        if before.value.filter != s.offlineBox.value.filter {
            remapOffline(from: before)
            s.refreshArt()  // the main menu covers: downloaded albums only (Codex on #1000)
        }
        let loads = top.loading && Self.limitsLoad(top.screen) && s.offlineBox.value.path == false  // Q8
        let clock = s.offlineBox.value.loading
        if !loads {
            if clock != nil { s.offlineBox.value.loading = nil }
        } else if clock?.depth != s.stack.count || clock?.token != top.token {
            s.offlineBox.value.loading = LoadClock(depth: s.stack.count, token: top.token, since: now)
        }
    }

    /// Before the reducer: the late answer of a read that the 10 s limit cut (CTO Q8) loads its
    /// frame again, so the built handler takes it as on time: songs fill the list, a failed
    /// read shows the error look again. A frame tried again (a new token) drops it, as built.
    mutating func offlineLate() {
        guard s.features.offlineMode, let cut = s.offlineBox.value.cut else { return }
        let token: Int
        switch action {
        case .playlistsLoaded(let t, _), .artistsLoaded(let t, _), .tracksLoaded(let t, _, _), .readFailed(let t, _): token = t
        default: return
        }
        guard token == cut.token else { return }
        s.offlineBox.value.cut = nil
        guard s.stack.count == cut.depth, top.token == cut.token, top.error, !top.loading else { return }
        top.error = false
        top.loading = true
    }

    /// The list screens that the 10 s load limit covers.
    static func limitsLoad(_ screen: Screen) -> Bool {
        switch screen {
        case .tracks, .albumPanel, .playlists, .artists, .albums, .coverFlow: true
        default: false
        }
    }

    /// Each list frame keeps its selected row by its ID, else goes to the top.
    @inline(never) mutating func remapOffline(from before: Heap<PhoneOffline>) {
        let after = s.offlineBox
        s.offlineBox = before
        let old = s.stack.map { s.rows(for: $0) }
        s.offlineBox = after
        for i in s.stack.indices where !old[i].isEmpty {
            let frame = s.stack[i]
            guard Self.remaps(frame.screen) else { continue }
            let rows = s.rows(for: frame)
            let picked = old[i].indices.contains(frame.sel) ? old[i][frame.sel] : nil
            if let picked, let at = rows.firstIndex(of: picked) {
                s.stack[i].sel = at
                s.stack[i].off = max(0, at - (frame.sel - frame.off))
            } else {
                s.stack[i].sel = 0
                s.stack[i].off = 0
            }
            // Codex on #1000: Cover Flow remembers its album by ID (`keepCoverFlow`); keep it in step.
            if frame.screen == .coverFlow, s.coverFlowAlbums.indices.contains(s.stack[i].sel) {
                s.coverFlowAlbum = s.coverFlowAlbums[s.stack[i].sel].id
            }
        }
    }

    static func remaps(_ screen: Screen) -> Bool {
        switch screen {
        case .tracks, .albumPanel, .playlists, .artists, .albums, .coverFlow, .artistAlbums: true
        default: false
        }
    }
}
