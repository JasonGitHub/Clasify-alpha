import Foundation

/// Tech debt row 1 (12-26): moved unchanged from `State.swift`. Cover Flow and Now Playing covers: the frame, the gesture, the cover tap and the cover lists and load order.
extension AppState {
    /// The time at which the Cover Flow hold ends with no answer; nil when no open holds.
    public var coverFlowHoldEnd: Double? {
        coverFlowHoldAt.map { $0 + (coverFlowHoldForAll ? Self.coverFlowAllHoldLimit : Self.coverFlowHoldLimit) }
    }

    /// CLA-306: a finger's drag or a flick's coast on the iPhone's Cover Flow strip.
    public var flowGesture: FlowGesture? {
        get { flowBox.value.gesture }
        set { flowBox.value.gesture = newValue }
    }

    var flowTok: Int {
        get { flowBox.value.token }
        set { flowBox.value.token = newValue }
    }

    /// CLA-306: the finger that is down came down on a coast and stopped it: its tap does nothing more.
    var flowCaught: Bool {
        get { flowBox.value.caught }
        set { flowBox.value.caught = newValue }
    }

    /// CLA-369: the direction of the last Cover Flow wheel step, for `FastSpin.oneWay`. In the
    /// heap box, so `AppState` does not grow.
    var coverFlowStepSign: Int {
        get { flowBox.value.stepSign }
        set { flowBox.value.stepSign = newValue }
    }

    /// The Cover Flow frame, while Cover Flow or its song panel shows. Its `sel` is the album
    /// in the middle, also while the panel shows the album's songs.
    public var coverFlowFrame: Frame? {
        switch top.screen {
        case .coverFlow, .albumPanel: stack.last { $0.screen == .coverFlow }
        default: nil
        }
    }

    /// The song panel's cover can fly to Now Playing and back (card AH): only while Clasify is online.
    public var canFly: Bool { !offline }

    /// Now Playing over Cover Flow's covers, playing the middle album: Play there flew its cover
    /// to Now Playing (CLA-173, card CI 397 A). Not offline: a plain slide.
    public var nowOverCovers: Bool {
        guard canFly, top.screen == .now, stack.count >= 2, stack[stack.count - 2].screen == .coverFlow else { return false }
        let sel = stack[stack.count - 2].sel
        let albums = coverFlowAlbums
        return albums.indices.contains(sel) && current?.playlist == albums[sel].id
    }

    /// Now Playing over Cover Flow's song panel, reached by the cover's flight (card AH). Only
    /// while the panel's album plays: after a failed load brings back another track, Now
    /// Playing shows that track's cover, so no panel cover may fly back. CLA-257: or while the
    /// playing song is from the panel's album, as after a cover tap: Now Playing shows that
    /// album's cover.
    public var nowOverPanel: Bool {
        guard canFly, top.screen == .now, stack.count >= 2, case .albumPanel(let album) = stack[stack.count - 2].screen,
            let current
        else {
            return false
        }
        return current.playlist == album || track(current).flatMap(coverFlowAlbumID) == album
    }

    /// CLA-257: the album that a tap on Now Playing's cover opens, and its place in Cover Flow:
    /// the playing song's album, when Cover Flow shows it and the service has the tap
    /// (`LibraryWords.coverOpensAlbum`). Nil: the cover takes no tap, so it does not click.
    public var coverTapAlbum: (id: String, index: Int)? {
        guard words.coverOpensAlbum, top.screen == .now, stack.first?.screen == .main,
            let current, let song = track(current), let album = coverFlowAlbumID(of: song),
            let index = coverFlowIndex[album]
        else { return nil }
        return (album, index)
    }

    /// CLA-257: the tap whose fly back waits: the skin sends `.nowCoverFly` with it once Cover
    /// Flow's view is under Now Playing.
    public var coverTapToken: Int? { coverTap?.token }

    /// `coverFlowAlbums`' places by album ID.
    var coverFlowIndex: [String: Int] {
        albumLists.coverFlowIndex {
            Dictionary(coverFlowAlbums.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
    }

    /// CLA-257: the Cover Flow album of a song: its own album when Cover Flow shows it, else the
    /// library album that it joins by CLA-250's rule. A song from a playlist or Favorite Songs
    /// has an album ID made from its album's name and artist, not the library album's ID.
    func coverFlowAlbumID(of song: Track) -> String? {
        guard let album = song.album else { return nil }
        if coverFlowIndex[album.id] != nil { return album.id }
        // CLA-340: a library song of a library album shown as its outside album.
        if let joined = libraryJoins[album.id]?.outside, coverFlowIndex[joined] != nil { return joined }
        // Codex on #917: an outside ID that moved (artist line to picture, CLA-333) or whose
        // playlist songs left (shown as its library album) finds the entry Cover Flow shows.
        // Kept per ID: Now Playing reads this at each render (`coverTapAlbum`, `nowOverPanel`).
        let moved = albumLists.movedEntry(album.id) {
            coverFlowIndex(of: album.id, in: coverFlowAlbums).map { coverFlowAlbums[$0].id }
        }
        if let moved { return moved }
        guard let joined = nameArtistJoins[Album.joinKey(album.name, song.artist)], coverFlowIndex[joined] != nil else { return nil }
        return joined
    }

    /// CLA-257: the library albums (`albumsList`) by their join key (CLA-250): the album's name
    /// with each of its songs' artists, and with its album artist.
    var nameArtistJoins: [String: String] {
        albumLists.albumJoins {
            var joins: [String: String] = [:]
            for track in tracks(in: albumsList) {
                guard let album = track.album else { continue }
                joins[Album.joinKey(album.name, track.artist)] = joins[Album.joinKey(album.name, track.artist)] ?? album.id
                if let artist = album.artist { joins[Album.joinKey(album.name, artist)] = joins[Album.joinKey(album.name, artist)] ?? album.id }
            }
            return joins
        }
    }

    /// #1340 (log only): why Now Playing's cover takes no tap (`coverTapAlbum` is nil), with the
    /// steps of `coverFlowAlbumID(of:)` that missed. Nil when it takes the tap, or when Now
    /// Playing shows no song.
    public var coverTapMiss: CoverTapMiss? {
        guard top.screen == .now, let current, let song = track(current), coverTapAlbum == nil else { return nil }
        guard words.coverOpensAlbum else { return .serviceHasNoTap }
        guard stack.first?.screen == .main else { return .notFromMain }
        guard let album = song.album else { return .noAlbum }
        let shown = { (id: String?) -> CoverTapMiss.Step in id.map { coverFlowIndex[$0] != nil ? .shown : .notShown } ?? .none }
        let joins = nameArtistJoins
        let picture: CoverTapMiss.Step = OutsideAlbum.hasPicture(album.id)
            ? shown(LibraryJoin.libraryAlbum(forOutside: album.id, in: allTracks(in: albumsList))) : .noKey
        return .notShown(CoverTapMiss.Steps(
            library: shown(libraryJoins[album.id]?.outside),
            moved: shown(coverFlowIndex(of: album.id, in: coverFlowAlbums).map { coverFlowAlbums[$0].id }),
            nameArtist: shown(joins[Album.joinKey(album.name, song.artist)]),
            albumArtist: album.artist.map { shown(joins[Album.joinKey(album.name, $0)]) } ?? .noKey,
            titlePicture: picture))
    }

    /// CLA-220: Cover Flow's covers: the albums, and with the setting All (where the service has
    /// it) the playlists too, mixed in the same order by name. A playlist is an `Album` with the
    /// playlist's ID and name and no artist; its songs, Play and the song panel go by that ID,
    /// as for an album. Only Cover Flow reads this list; the skins' labels say "Playlist".
    public var coverFlowAlbums: [Album] { albumLists.coverFlow { makeCoverFlowAlbums() } }

    private func makeCoverFlowAlbums() -> [Album] {
        let playlists = coverFlowPlaylists.map { Album(id: $0.id, name: $0.name) }
        guard !playlists.isEmpty else { return albums }
        let keyed = (albums + playlists).map { (key: Album.SortKey($0.name), album: $0) }
        return keyed.sorted { ($0.key, $0.album.id) < ($1.key, $1.album.id) }.map(\.album)
    }

    /// CLA-333: the place in `albums` (Cover Flow's) of album `id`, or of the album its old
    /// artist-line ID moved to (`OutsideAlbum.moved`), so Cover Flow stays on the same album.
    func coverFlowIndex(of id: String, in albums: [Album]) -> Int? {
        if let index = albums.firstIndex(where: { $0.id == id }) { return index }
        // CLA-340: a library album shown as its outside album; an outside album whose playlist
        // songs left, shown as its library album.
        let moved = libraryJoins[id]?.outside ?? OutsideAlbum.moved(id, in: albumTracks)
            ?? (OutsideAlbum.hasPicture(id) ? LibraryJoin.libraryAlbum(forOutside: id, in: allTracks(in: albumsList)) : nil)
        guard let moved else { return nil }
        return albums.firstIndex { $0.id == moved }
    }

    /// CLA-220: the playlists that Cover Flow shows: none with Albums only or where the service
    /// has no playlist covers (Spotify, On This Mac).
    var coverFlowPlaylists: [Playlist] {
        guard coverFlowPlaylistsShown else { return [] }
        return library.filter { !Playlist.isHidden($0.id) && showsOffline(playlist: $0.id) }  // CLA-365
    }

    /// Cover Flow shows playlists at all (Apple Music, the setting All).
    var coverFlowPlaylistsShown: Bool { words.coverFlowPlaylists && coverFlowShows == .all }

    /// A Cover Flow cover by its ID: an album (`album(_:)`), or a playlist that Cover Flow shows.
    public func coverFlowItem(_ id: String) -> Album? {
        if Album.isID(id) { return album(id) }
        return coverFlowPlaylists.first { $0.id == id }.map { Album(id: $0.id, name: $0.name) }
    }

    /// The cover ID of each album in Liked Songs, by album ID: the cover of its first song
    /// that has one. Cover Flow draws the albums with these.
    /// Smooth moves C1: kept in `albumLists` until an input changes (`AlbumListCache.covers`).
    public var albumCovers: [String: String] { albumLists.covers(large: false) { albumCoverIDs(large: false) } }

    /// CLA-202: the large cover ID (`Track.largeCoverID`) of each album that has one, from the
    /// same song as `albumCovers`. The phone draws Cover Flow's covers over 300 pixels.
    public var albumLargeCovers: [String: String] { albumLists.covers(large: true) { albumCoverIDs(large: true) } }

    /// CLA-202: the large cover IDs that Cover Flow draws now: the middle album's and those of
    /// the `coverFlowLargeNear` albums on each side. Empty when Cover Flow does not show. The
    /// phone's cover loader keeps them in memory, so a turn back to them never waits for disk.
    public var coverFlowLargeCovers: Set<String> { coverFlowLargeCovers(at: coverFlowFrame) }

    /// Plan 3 PR 3: `coverFlowLargeCovers` for Cover Flow's frame `frame` (nil: none). `pos`:
    /// where the strip shows during a drag, a coast or the thumb's follow (nil: at rest on
    /// `frame.sel`); `CoverFlowStrip` draws the large covers around `pos` rounded.
    func coverFlowLargeCovers(at frame: Frame?, pos: Double? = nil) -> Set<String> {
        guard let frame else { return [] }
        let list = coverFlowAlbums  // CLA-220: with the playlists in it
        guard !list.isEmpty else { return [] }
        let large = albumLargeCovers, near = Self.coverFlowLargeNear
        let last = list.count - 1, mid = min(max(pos.map { Int($0.rounded()) } ?? frame.sel, 0), last)
        return Set(list[max(0, mid - near)...min(last, mid + near)].compactMap { large[$0.id] })
    }

    /// CLA-235: the cover IDs that Cover Flow draws now, which the cover loader keeps: the small
    /// covers of the middle item and `coverFlowSmallNear` on each side of `coverFlowAlbums`
    /// (playlists included, CLA-220), and with `large` (the phone) `coverFlowLargeCovers`.
    /// Empty when Cover Flow does not show.
    public func coverFlowCovers(large: Bool) -> Set<String> { coverFlowCovers(large: large, at: coverFlowFrame) }

    /// Plan 3 PR 3: `coverFlowCovers` for Cover Flow's frame `frame` (nil: none). `pos`: where
    /// the strip shows during a drag, a coast or the thumb's follow (nil: at rest on
    /// `frame.sel`). Between two places `CoverFlowStrip` draws `coverFlowSmallNear` beyond each
    /// of the two nearest (its `low...high`), so one more on the far side than at rest.
    func coverFlowCovers(large: Bool, at frame: Frame?, pos: Double? = nil) -> Set<String> {
        guard let frame else { return [] }
        let list = coverFlowAlbums, covers = albumCovers
        var ids: Set<String> = []
        if !list.isEmpty {
            let near = Self.coverFlowSmallNear
            let last = list.count - 1, clamp = { (k: Int) in min(max(k, 0), last) }
            let down = clamp(pos.map { Int($0.rounded(.down)) } ?? frame.sel), up = clamp(pos.map { Int($0.rounded(.up)) } ?? frame.sel)
            for item in list[max(0, down - near)...min(last, up + near)] {
                if let id = covers[item.id] { ids.insert(id) }
            }
        }
        if large { ids.formUnion(coverFlowLargeCovers(at: frame, pos: pos)) }
        return ids
    }

    /// Plan 3 PR 3 (the glide step of the cover ask test): where Cover Flow's strip shows at
    /// `now` while a finger drags it, it coasts, or it follows the thumb; nil at rest. The same
    /// place `PocketCoverFlow` draws (`flowShownPos`, else `wheelShownPos`).
    public func coverFlowShownPos(at now: Double) -> Double? {
        flowShownPos(at: now) ?? wheelShownPos(at: now)
    }

    /// CLA-367 (log only): the albums Cover Flow draws now (as `coverFlowCovers`) that have no
    /// cover ID, so they show the notes. Playlists are left out: many have no cover of their own.
    /// Empty when Cover Flow does not show.
    public var coverFlowAlbumsWithNoCover: Set<String> {
        guard let frame = coverFlowFrame else { return [] }
        let list = coverFlowAlbums, covers = albumCovers
        guard !list.isEmpty else { return [] }
        let sel = min(max(frame.sel, 0), list.count - 1), near = Self.coverFlowSmallNear
        return Set(list[max(0, sel - near)...min(list.count - 1, sel + near)].lazy
            .filter { Album.isID($0.id) && covers[$0.id] == nil }.map(\.id))
    }

    /// CLA-308 (log only): the covers a person can see at rest, each with its album's small
    /// cover: the small covers `coverFlowSmallNear - 1` places on each side of the middle, and
    /// the large covers of `coverFlowLargeCovers` (a large cover shows its album too, Codex on
    /// #967). `CoverFlowStrip` draws one more on each side, fully clear at rest (it fades in
    /// during a glide). Empty when Cover Flow does not show.
    public var coverFlowVisibleCovers: [String: String] {
        guard let frame = coverFlowFrame else { return [:] }
        let list = coverFlowAlbums, covers = albumCovers, large = albumLargeCovers
        guard !list.isEmpty else { return [:] }
        let sel = min(max(frame.sel, 0), list.count - 1), near = Self.coverFlowSmallNear - 1
        var ids: [String: String] = [:]
        for (k, item) in list.enumerated() where abs(k - sel) <= near {
            guard let small = covers[item.id] else { continue }
            ids[small] = small
            if abs(k - sel) <= Self.coverFlowLargeNear, let big = large[item.id] { ids[big] = small }
        }
        return ids
    }

    /// CLA-308: the small cover IDs within `near` places of Cover Flow's middle, in the order
    /// to load them: the middle, then outward. `ahead` is the way the spin goes (> 0: later
    /// albums, < 0: earlier ones, 0: no spin yet). With a spin, a place behind counts as twice
    /// as far, so the covers ahead come first. With none, both sides take turns, later first.
    /// Empty when Cover Flow does not show or `near` is 0.
    public func coverFlowPreload(near: Int, ahead: Int) -> [String] {
        guard near > 0, let frame = coverFlowFrame else { return [] }
        let list = coverFlowAlbums, covers = albumCovers
        guard !list.isEmpty else { return [] }
        let sel = min(max(frame.sel, 0), list.count - 1)
        var ids: [String] = [], seen: Set<String> = []
        func add(_ index: Int) {
            guard list.indices.contains(index), let id = covers[list[index].id], seen.insert(id).inserted else { return }
            ids.append(id)
        }
        add(sel)
        if ahead == 0 {
            for d in 1...near { add(sel + d); add(sel - d) }
        } else {
            let way = ahead > 0 ? 1 : -1
            for k in 1...(2 * near) {
                if k <= near { add(sel + way * k) }
                if k % 2 == 0 { add(sel - way * k / 2) }
            }
        }
        return ids
    }

    /// CLA-308 (plan 2, step 2): the order in which the phone's cover loader starts Cover Flow's
    /// loads, at most `CoverFlowLoads.inFlight` at a time: first the middle's large cover (the
    /// one that shows where the strip stops, CTO 12-17), then the drawn small covers (nearest
    /// first, the way of the spin first), then the other large covers (`coverFlowLargeNear`
    /// places, nearest first), then the rest of the ring (`coverFlowPreload` with `near`; 0
    /// after a memory warning: no ring). Each cover once. A cover that leaves this list before
    /// its load starts is never loaded. Empty when Cover Flow does not show.
    /// `now` (plan 3 PR 3, Codex on #1130): while the strip shows away from `sel` (a drag, a
    /// coast, the thumb's follow, where `sel` runs ahead of the spring), the covers it draws
    /// there (`coversInUse`) that the order above lacks come right after the large covers near
    /// `sel`, before the ring: they are on screen now, the ring is only read ahead. So every
    /// Cover Flow cover in use starts through the line, within its limit.
    public func coverFlowLoadOrder(near: Int, ahead: Int, now: Double? = nil) -> [String] {
        guard let frame = coverFlowFrame else { return [] }
        let list = coverFlowAlbums
        guard !list.isEmpty else { return [] }
        var ids: [String] = [], seen: Set<String> = []
        func add(_ id: String?) {
            guard let id, seen.insert(id).inserted else { return }
            ids.append(id)
        }
        let large = albumLargeCovers, sel = min(max(frame.sel, 0), list.count - 1), way = ahead < 0 ? -1 : 1
        add(large[list[sel].id])
        coverFlowPreload(near: Self.coverFlowSmallNear, ahead: ahead).forEach(add)
        for i in [sel] + (1...Self.coverFlowLargeNear).flatMap({ [sel + way * $0, sel - way * $0] })
        where list.indices.contains(i) {
            add(large[list[i].id])
        }
        if let now, let pos = coverFlowShownPos(at: now) {
            let drawn = coverFlowCovers(large: true, at: frame, pos: pos), small = albumCovers
            let last = list.count - 1, span = Self.coverFlowSmallNear + 1
            let low = min(max(Int(pos.rounded(.down)) - span, 0), last), high = max(min(Int(pos.rounded(.up)) + span, last), low)
            let nearest = (low...high).sorted { abs(Double($0) - pos) < abs(Double($1) - pos) }
            for k in nearest { if let id = large[list[k].id], drawn.contains(id) { add(id) } }
            for k in nearest { if let id = small[list[k].id], drawn.contains(id) { add(id) } }
        }
        if near > 0 { coverFlowPreload(near: max(near, Self.coverFlowSmallNear), ahead: ahead).forEach(add) }
        return ids
    }

    func albumCoverIDs(large: Bool) -> [String: String] {
        var covers: [String: String] = [:]
        var seen: Set<String> = []
        for track in withoutExtraOwnCovers(albumTracks) {
            guard let album = track.album?.id, !seen.contains(album), let cover = track.coverID else { continue }
            seen.insert(album)
            if let id = large ? track.largeCoverID : cover { covers[album] = id }
        }
        // CLA-220: a playlist in Cover Flow shows its own cover. CLA-254 (Jason 16:32 JST 12-13):
        // a playlist with no own picture, such as "Purchased Music", takes the cover of its first
        // song that has one: from its songs in the state when they are read (so it follows a
        // reread), else the one the library found with the list (`coverFromSong`). One look-up
        // per playlist, stopping at the first song with a cover.
        for playlist in coverFlowPlaylists {
            if let cover = coverFlowCover(playlist), let id = large ? cover.large : cover.small { covers[playlist.id] = id }
        }
        return covers
    }

    /// The small and large cover that Cover Flow shows for a playlist (CLA-220, CLA-254, see
    /// `albumCoverIDs`). Nil: no cover.
    func coverFlowCover(_ playlist: Playlist) -> (small: String, large: String?)? {
        let own = playlist.coverID != nil && !playlist.coverFromSong
        if !own, let song = Playlist.songCover(playlist.tracks, serverFirst: features.ownCovers) { return song }
        return playlist.coverID.map { ($0, playlist.largeCoverID) }
    }

    /// The big letter that Cover Flow shows during a fast spin: the letter of the album in the
    /// middle. Nil when it is hidden.
    public var coverFlowLetter: String? {
        guard letterUntil > 0, top.screen == .coverFlow else { return nil }
        let list = coverFlowAlbums
        return list.indices.contains(top.sel) ? Album.letter(list[top.sel].name) : nil
    }
}
