import Foundation

/// Tech debt row 1 (12-26): moved unchanged from `State.swift`. Album art: the art pool, its renew loop and the covers to remember.
extension AppState {
    /// Picks the covers of the main menu's right side for `artRow`, into `mainArt`:
    /// - Now Playing: the playing track's cover only.
    /// - Playlists: albums from the playlists already read, or `albumsList` until one is read.
    /// - Liked Songs, Shuffle Songs and Settings: `artPool`, the covers that Cover Flow shows
    ///   (CLA-303): albums from `albumsList` (Liked Songs on Spotify, the library on Apple
    ///   Music), which setup reads, and on Apple Music its outside albums and playlists too.
    /// - A playlist on the Playlists screen, or an artist on the Artists screen (CLA-222): albums
    ///   from its songs. Until they are read, or when the read failed or has no covers, the covers
    ///   that show stay.
    /// - "All" on an artist's albums (CLA-406): as the artist's row, so its covers stay at the open.
    /// - An album on the Albums screen, or on an artist's albums: that album's cover.
    /// Up to `mainArtCount` albums, each cover once, in a random order that `artSeed` sets.
    /// With none of these, the playing track's cover. Tracks with no cover are left out.
    public mutating func refreshArt() {
        let playing = current.flatMap { track($0) }.flatMap { $0.coverID == nil ? nil : $0 }
        var pool: [Track]
        switch artRow {
        case .playlist(let id)?, .artist(let id)?, .artistSongs(let id)?, .album(let id)?:
            let known = Album.isID(id) || isLoaded(.tracks(playlist: id))  // an album has its liked songs before a read
            let songs = known ? tracks(in: id) : []
            let picks = Self.albums(withoutExtraOwnCovers(songs), seed: artSeed, count: mainArtCount)
            if !picks.isEmpty { mainArt = picks; artPicked = nil } else if let song = songWaitingForCover(songs) { mainArt = [song]; artPicked = nil }
            return
        case .nowPlaying?:
            pool = []
        case .playlists?:
            pool = playlistsArtPool
        default:
            if resumeSongComes, !rememberedArt.isEmpty { return }  // CLA-415: the remembered covers stay for it
            pool = artPool  // CLA-303: Cover Flow's albums and playlists
            // CLA-315 (Jason 01:11 JST 12-15: the cover changed several times on the first load):
            // the pool grows with each library read, and a bigger pool gave another set each time.
            // A full set that shows stays while all its covers are still in the pool; the new ones
            // join at the next set (`renewArt`).
            if artPicked == artSeed, mainArt.count == mainArtCount,
               Set(mainArt.compactMap(\.coverID)).isSubset(of: Set(pool.compactMap(\.coverID))) {
                nextArtPool = -1  // the pool may have changed: `armArtLoop` picks the next set again (Codex on #869)
                return
            }
        }
        // CLA-303: after a loop, the set that `renewArt` took (the same seed, skip and avoid).
        let skip = artRow.map(Self.renews) ?? true ? artSkip : []
        var picks = Self.artSet(pool, skip: skip, avoid: artAvoid, seed: artSeed, count: mainArtCount)
        let fromPool = !picks.isEmpty && !(artRow.map { $0 == .nowPlaying || $0 == .playlists } ?? false)
        if picks.isEmpty, let playing { picks = [playing] }
        mainArt = takeOverRemembered(picks)
        artPicked = fromPool ? artSeed : nil
    }

    /// The songs that the Playlists row's covers come from (see `refreshArt`).
    private var playlistsArtPool: [Track] {
        let offline = features.offlineMode ? offlineBox.value.filter : nil  // CLA-365
        var pool = library.filter { !Playlist.isHidden($0.id) && loadedTracks.contains($0.id) }
            .flatMap(\.tracks).filter { offline?.has($0) ?? true }  // CLA-365: offline, downloaded songs only
        if !pool.contains(where: { $0.coverID != nil }) { pool = tracks(in: albumsList) }
        return withoutExtraOwnCovers(pool)
    }

    /// The covers that the main menu's `row` picks from; nil for a row with its own covers.
    private func menuPool(_ row: Row?) -> [Track]? {
        if row == .playlists { return playlistsArtPool }
        return row.map(Self.renews) ?? true ? artPool : nil
    }

    /// The iPhone's main menu closes: it opens next time with the covers that show now. When they
    /// are another row's (the selection just moved), with new ones of the selected row.
    /// `row`: the menu's selected row as it closed; `mainRow` is nil by now.
    mutating func pickMenuArt(row: Row?, seed: () -> Int) {
        guard platform == .phone, rememberedArt.isEmpty, let pool = menuPool(row) else { menuArt = []; return }
        let renews = { (r: Row?) in r.map(Self.renews) ?? true }
        if artRow == row || (renews(artRow) && renews(row)), !mainArt.isEmpty { menuArt = mainArt; return }
        artSeed = seed(); artSkip = []; artAvoid = nil; artPicked = nil
        menuArt = Self.artSet(pool, skip: [], avoid: nil, seed: artSeed, count: mainArtCount)
    }

    /// The iPhone's main menu opens again: it takes `menuArt`, when all its covers are still in the
    /// pool of the selected row. False: `refreshArt` picks, as at the first open.
    mutating func takeMenuArt() -> Bool {
        var set = menuArt
        menuArt = []
        guard !set.isEmpty, rememberedArt.isEmpty, let pool = menuPool(mainRow),
              Set(set.compactMap(\.coverID)).isSubset(of: Set(pool.compactMap(\.coverID))) else { return false }
        // More covers came while the menu was closed: they follow the ones that waited.
        if set.count < mainArtCount {
            let there = Set(set.compactMap(\.coverID))
            set += Self.albums(pool.filter { !there.contains($0.coverID ?? "") }, seed: artSeed, count: mainArtCount - set.count)
        }
        mainArt = set
        artPicked = mainRow == .playlists ? nil : artSeed
        return true
    }

    /// #1425: for a row whose songs have no cover yet, while covers are on their way (`CoverReads`):
    /// its first song, so the panel shows the empty square and not the last row's cover. Nil when no
    /// covers come (offline, all in) or Apple has none for it: the covers that show stay, as before.
    func songWaitingForCover(_ songs: [Track]) -> Track? {
        guard !coverReads.running.isEmpty, songs.contains(where: \.coverUnknown) else { return nil }
        return songs.first { $0.coverID == nil }  // #1453: never an own cover that waits for the album's server cover
    }

    /// CLA-303 (Jason "ok" 14:26 JST 12-14): the covers of the main menu's default rows: those
    /// of Cover Flow. One track for each album of `albumTracks` (the library's albums, and with
    /// `albumsHaveAll` the outside albums, CLA-250), then a cover-only track for each playlist
    /// that Cover Flow shows (`coverFlowPlaylists`, CLA-220) with its Cover Flow cover (CLA-254).
    /// A cover that two of them share is in once. On Spotify the same covers as `albumsList`'s.
    /// Kept in `albumLists` until an input changes, as `albums` is: `refreshArt` runs often.
    var artPool: [Track] { albumLists.artPool { makeArtPool() } }

    private func makeArtPool() -> [Track] {
        makeArtPool(offline: features.offlineMode ? offlineBox.value.filter : nil, playlists: coverFlowPlaylists)  // CLA-365 (Codex on #1000)
    }

    /// The pool with these downloaded songs only (nil: all) and these playlists. `downloadedArt`
    /// asks it with the downloaded set while online too.
    func makeArtPool(offline: DownloadedSet?, playlists: [Playlist]) -> [Track] {
        var seen: Set<String> = []
        var albums: Set<String> = []
        var pool: [Track] = []
        for track in withoutExtraOwnCovers(albumTracks.filter { offline?.has($0) ?? true }) {
            // An album's cover is its first song's with one, as in Cover Flow (`albumCoverIDs`).
            guard let id = track.coverID else { continue }
            if let album = track.album?.id, !albums.insert(album).inserted { continue }
            guard seen.insert(id).inserted else { continue }
            pool.append(track)
        }
        for playlist in playlists {
            guard let cover = coverFlowCover(playlist), seen.insert(cover.small).inserted else { continue }
            pool.append(Track(id: playlist.id, title: playlist.name, artist: "", duration: 0, coverID: cover.small, largeCoverID: cover.large))
        }
        return pool
    }

    /// CLA-303: a main menu row whose covers come from `artPool`, so they change set after each
    /// loop. Now Playing, Playlists and the rows with their own covers keep theirs.
    static func renews(_ row: Row) -> Bool {
        switch row {
        case .playlist, .artist, .artistSongs, .album, .nowPlaying, .playlists: false
        default: true
        }
    }

    /// CLA-303: the main menu's covers change set: Apple Music, the main menu on top with a
    /// default row (`renews`), and more covers in the pool than a set holds.
    var artRenews: Bool {
        service == .appleMusic && top.screen == .main && (artRow.map(Self.renews) ?? true)
            && artPool.count > mainArtCount
    }

    /// CLA-303: `count` covers of `pool` in `seed`'s order, those not in `skip` first, then
    /// those in it, never `avoid` first. With an empty `skip`, `albums`.
    static func artSet(_ pool: [Track], skip: Set<String>, avoid: String?, seed: Int, count: Int) -> [Track] {
        guard !skip.isEmpty else { return albums(pool, seed: seed, count: count) }
        let fresh = albums(pool.filter { !skip.contains($0.coverID ?? "") }, seed: seed, count: count)
        let old = albums(pool.filter { skip.contains($0.coverID ?? "") && $0.coverID != avoid }, seed: seed, count: count - fresh.count)
        let picks = fresh + old
        return picks.first?.coverID == avoid ? Array(picks.dropFirst()) : picks
    }

    /// CLA-303: the next time a set changes, after `now`: the end of a loop of `MainArt`,
    /// counted from `artSetAt`, less `artLead`.
    func nextArtLoop(after now: Double) -> Double {
        let period = mainArtSlot * Double(max(mainArt.count, 1))
        let loops = max(1, ((now - artSetAt + Self.artLead) / period).rounded(.down) + 1)
        return artSetAt + loops * period - Self.artLead
    }

    /// CLA-303: after each action. A set that (re)started on the screen starts its clock and
    /// picks the next set. While the covers change set, the next change is due at the end of
    /// the loop; otherwise nothing is due.
    mutating func armArtLoop(now: Double, restarted: Bool, seed: () -> Int) {
        if restarted || artSetAt == 0 { artSetAt = now }
        guard artRenews else { artLoopUntil = 0; nextArt = []; return }
        let pool = artPool
        if restarted || nextArt.isEmpty || pool.count != nextArtPool {
            if restarted || nextArt.isEmpty { nextArtSeed = seed() }  // a grown pool keeps the seed
            nextArt = Self.artSet(pool, skip: Set(mainArt.compactMap(\.coverID)), avoid: mainArt.last?.coverID, seed: nextArtSeed, count: mainArtCount)
            nextArtPool = pool.count
        }
        if restarted || artLoopUntil == 0 { artLoopUntil = nextArtLoop(after: now) }
    }

    /// CLA-303: the next set takes over; `refreshArt` keeps it (same seed, skip and avoid).
    mutating func renewArt() {
        guard artRenews, !nextArt.isEmpty else { artLoopUntil = 0; return }
        artSkip = Set(mainArt.compactMap(\.coverID))
        artAvoid = mainArt.last?.coverID
        artSeed = nextArtSeed
        artPicked = nextArtSeed  // CLA-315: this set stays as the pool grows, as a picked one
        mainArt = nextArt
        nextArt = []
        artLoopUntil = 0
    }

    /// CLA-202: with no covers of its own yet, the main menu keeps the remembered ones. Once it
    /// has its own, they take over and the remembered ones are forgotten. When they are the same
    /// covers, they keep the remembered order, so the panel does not fade to itself.
    mutating func takeOverRemembered(_ picks: [Track]) -> [Track] {
        guard !rememberedArt.isEmpty else { return picks }
        guard !picks.isEmpty else { return rememberedArt.map(\.track) }
        let order = rememberedArt.map(\.coverID)
        rememberedArt = []
        guard Set(picks.compactMap(\.coverID)) == Set(order) else { return picks }
        return picks.sorted { (order.firstIndex(of: $0.coverID ?? "") ?? 0) < (order.firstIndex(of: $1.coverID ?? "") ?? 0) }
    }

    /// CLA-202: the main menu covers to keep for the next launch: the ones that show, while
    /// signed in, and only covers that `CoverDisk` keeps (Apple's image server). No song names or
    /// other library data. Empty when signed out, so the app forgets them.
    /// CLA-415: with a song on screen, its cover only: the next launch brings the song back with Now
    /// Playing on top, so its cover is there from the start and no other set shows before it.
    public var coversToRemember: [RememberedCover] {
        guard signedIn else { return [] }
        func covers(_ tracks: [Track]) -> [RememberedCover] {
            tracks.compactMap { track in
                track.coverID.map { RememberedCover(coverID: $0, largeCoverID: track.largeCoverID) }
            }.filter(\.allowed)
        }
        let playing = covers(current.flatMap { track($0) }.map { [$0] } ?? [])
        return playing.isEmpty ? covers(mainArt) : playing
    }
}
