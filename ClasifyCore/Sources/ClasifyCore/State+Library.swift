import Foundation

/// Tech debt row 1 (12-26): moved unchanged from `State.swift`. The library as the screens read it: lists, albums, songs, joins and read state.
extension AppState {
    /// CLA-308: changes each time an input of the album lists changes (`library`, `artists`,
    /// `artistsLoaded`, `words`, `songsScope`, `coverFlowShows`), so the phone knows when the
    /// Cover Flow covers may have changed. A count, not the lists: no compare needed.
    public var albumListsGeneration: Int { albumLists.generation }

    /// The list that Albums and Cover Flow group into albums, from the `Library`.
    public var albumsList: String { words.albumsList }

    /// The list Shuffle Songs plays. With the library rows (Apple Music), all library songs,
    /// the same as the Songs list, as on an iPod (change 278). Else the liked list.
    public var shuffleList: String { words.libraryRows ? Playlist.songsID : Playlist.likedSongsID }

    /// CLA-223: the list that the Songs row opens and Shuffle Songs plays: `Playlist.allSongsID`
    /// with the Songs setting All (where the service has it), else `shuffleList`.
    public var shuffleTarget: String { words.songsScopeRow && songsScope == .all ? Playlist.allSongsID : shuffleList }

    /// The liked list's name on the active service.
    public var likedSongsName: String {
        get { words.likedSongs }
        set { words.likedSongs = newValue }
    }

    /// CLA-323: the song on screen came back paused after such a failure and nothing is loaded:
    /// Play retries the failed pick; Next, Prev and a seek send nothing to the player.
    public var oldSongUnloaded: Bool { failStopped && failedPick != nil && !isPlaying }

    /// Up to `count` tracks with distinct covers, in a random order that `seed` sets.
    static func albums(_ tracks: [Track], seed: Int, count: Int) -> [Track] {
        var seen: Set<String> = []
        var pool: [(key: UInt64, id: String, track: Track)] = []
        for track in tracks {
            guard let id = track.coverID, seen.insert(id).inserted else { continue }
            pool.append((mix(seed, id), id, track))
        }
        pool.sort { $0.key != $1.key ? $0.key < $1.key : $0.id < $1.id }
        return pool.prefix(count).map(\.track)
    }

    /// A stable hash of the seed and a cover ID (FNV-1a). Swift's `Hasher` changes with each launch.
    static func mix(_ seed: Int, _ id: String) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325 ^ UInt64(truncatingIfNeeded: seed)
        for byte in id.utf8 { h = (h ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return h
    }

    /// How a change from screen `a` to screen `b`, either way, moves. `whole` is true when one
    /// of them is a half screen and the other is not. `fly` is false when the cover cannot fly
    /// to Now Playing (`canFly`): then that change pushes.
    public static func move(between a: Screen, and b: Screen, whole: Bool, fly: Bool = true) -> NavMove {
        func isPanel(_ s: Screen) -> Bool { if case .albumPanel = s { true } else { false } }
        func either(_ x: (Screen) -> Bool, _ y: (Screen) -> Bool) -> Bool { (x(a) && y(b)) || (y(a) && x(b)) }
        if whole && either({ $0 == .main }, { $0 == .coverFlow }) { return .doors }
        if either({ $0 == .coverFlow }, isPanel) { return .flip }
        if fly && either({ isPanel($0) || $0 == .coverFlow }, { $0 == .now }) { return .fly }
        return .push
    }

    /// The screen's list is already in the state, so it opens without a read.
    public func isLoaded(_ screen: Screen) -> Bool {
        switch screen {
        case .playlists: playlistsLoaded
        case .artists: artistsLoaded
        case .tracks(let id), .albumPanel(let id), .nowLoading(let id): loadedTracks.contains(id)
        case .albums, .coverFlow, .yourMusic, .artistAlbums: loadedTracks.contains(albumsList)  // CLA-406
        default: true
        }
    }

    /// The `readAt` key of a list screen: the playlist ID that it reads, or "" for the playlist list.
    /// `albums` is the list that Albums, Cover Flow and setup read (`albumsList`).
    public static func readKey(_ screen: Screen, albums: String = Playlist.likedSongsID) -> String {
        switch screen {
        case .tracks(let id), .albumPanel(let id), .nowLoading(let id): id  // an album reads all its songs (CLA-46)
        case .albums, .coverFlow, .yourMusic, .artistAlbums: albums  // setup reads it first
        default: ""
        }
    }

    /// The `readAt` key of a list screen on the active service.
    public func readKey(_ screen: Screen) -> String { Self.readKey(screen, albums: albumsList) }

    /// A playlist's tracks. For an album ID, all songs of the album in album order, once read
    /// (CLA-46). Before that, its songs in Liked Songs in disc and track order, so the album's
    /// cover and a playing song from it can show.
    public func tracks(in playlist: String) -> [Track] {
        // CLA-365: offline, downloaded songs only. Every list, album, Cover Flow and the main
        // menu covers read songs here, so they follow.
        guard features.offlineMode, let set = offlineBox.value.filter else { return allTracks(in: playlist) }
        return albumLists.downloaded(playlist) { allTracks(in: playlist).filter(set.has) }
    }

    /// A playlist's tracks with no offline filter (CLA-365): the song that plays, and the reads
    /// that compare a new answer with the list.
    func allTracks(in playlist: String) -> [Track] {
        if let list = library.first(where: { $0.id == playlist }) { return list.tracks }
        if Playlist.outsideArtistName(playlist) != nil { return outsideArtistSongs(playlist) }  // CLA-250 step E
        guard Album.isID(playlist) else { return [] }
        return albumSongs(playlist)
    }

    /// The songs of album `id` in `albumsList`, in album order; CLA-250: for an album that only
    /// playlist songs have, with the Library setting All, its songs in the All list.
    func albumSongs(_ id: String) -> [Track] {
        let songs = Album.songs(id, in: libraryByAlbum[id] ?? [])
        guard songs.isEmpty && albumsHaveAll else { return songs }
        return Album.songs(id, in: outsideByAlbum[id] ?? [])
    }

    /// An album in Liked Songs, by its URI, with the artist as `albums` gives it. When its last
    /// song left Liked Songs, the album from its read songs (CLA-49), or of a kept track (such
    /// as the playing one), so the title bar, the song panel and Now Playing keep its name.
    public func album(_ id: String) -> Album? {
        let read = Album.isID(id) ? library.first(where: { $0.id == id })?.tracks : nil
        let track = libraryByAlbum[id]?.first
            ?? (albumsHaveAll ? outsideByAlbum[id]?.first : nil)  // CLA-250
            ?? read?.first { $0.album?.id == id } ?? extraTracks.first { $0.album?.id == id }
        guard let track, var album = track.album else { return nil }
        if album.artist == nil { album.artist = track.artist.isEmpty ? nil : track.artist }
        // CLA-333: an outside album keyed by its picture: the artist line its songs share.
        if albumsHaveAll, OutsideAlbum.hasPicture(id), let songs = outsideByAlbum[id], !songs.isEmpty {
            album.artist = OutsideAlbum.artist(songs.map { $0.album?.artist ?? $0.artist }) ?? album.artist
        }
        if let look = joinedLook(id) { album.name = look.name; album.artist = look.artist ?? album.artist }  // CLA-340
        return album
    }

    /// CLA-340: for an outside album that a library album joins, that library album's name and
    /// album artist (nil artist when it has none), which the joined entry shows.
    func joinedLook(_ id: String) -> (name: String, artist: String?)? {
        guard albumsHaveAll else { return nil }
        let joins = libraryJoins
        guard !joins.isEmpty, let own = joins.filter({ $0.value.outside == id }).keys.min(),
              let album = libraryByAlbum[own]?.first?.album else { return nil }
        return (album.name, album.artist.flatMap { $0.isEmpty ? nil : $0 })
    }

    /// The albums in Liked Songs, each once: names that start with a number or a symbol first,
    /// then A to Z, with no regard to case or accents. An album with no album artist from
    /// Spotify takes the artist of its first song.
    public var albums: [Album] { albumLists.albums { makeAlbums() } }

    private func makeAlbums() -> [Album] {
        var found: [String: Album] = [:]
        var order: [String] = []
        // CLA-333: the artist lines of the songs of each outside album keyed by its picture.
        var lines: [String: [String]] = [:]
        for track in albumTracks {
            // CLA-447: a song with no album name (a person's own file) gives no album row.
            guard var album = track.album, !album.name.allSatisfy(\.isWhitespace) else { continue }
            if OutsideAlbum.hasPicture(album.id) { lines[album.id, default: []].append(album.artist ?? track.artist) }
            guard found[album.id] == nil else { continue }
            if album.artist == nil { album.artist = track.artist.isEmpty ? nil : track.artist }
            found[album.id] = album
            order.append(album.id)
        }
        for (id, songs) in lines {
            guard var album = found[id] else { continue }
            album.artist = OutsideAlbum.artist(songs) ?? album.artist
            found[id] = album
        }
        // CLA-340 (CTO on #917): a joined entry keeps the outside album's ID and all its songs, and
        // shows the library album's name and album artist (Apple's own, as the library entry
        // showed before), else the outside line. The join needs the same title (`SortKey`), and
        // the order sorts by the title's `SortKey` and the ID only, so the entry does not move
        // when a hold-Center add joins it.
        if albumsHaveAll {
            for (own, join) in libraryJoins.sorted(by: { $0.key > $1.key }) {  // the lowest library ID wins, as in `joinedLook`
                guard var album = found[join.outside], let look = libraryByAlbum[own]?.first?.album else { continue }
                album.name = look.name
                if let artist = look.artist, !artist.isEmpty { album.artist = artist }
                found[join.outside] = album
            }
        }
        // CLA-365: offline, only albums with a downloaded song (`tracks(in:)` filters).
        let shown = features.offlineMode && offlineBox.value.filter != nil
            ? order.filter { !tracks(in: $0).isEmpty } : order
        let keyed = shown.compactMap { found[$0] }.map { album -> (key: Album.SortKey, album: Album) in
            (Album.SortKey(album.name), album)
        }
        return keyed.sorted { ($0.key, $0.album.id) < ($1.key, $1.album.id) }.map(\.album)
    }

    /// CLA-250: Albums and Cover Flow also show the albums of the playlist songs that are not in
    /// the library, where the service has the Library setting (`LibraryWords.songsScopeRow`) and
    /// it is All. With "Library only", or before the All list is read, only the library's albums.
    public var albumsHaveAll: Bool { words.songsScopeRow && songsScope == .all }

    /// CLA-259: the Artists setting counts: the service has the row, the account plays catalog
    /// songs, and the setting is Popular.
    public var artistsOpenPopular: Bool { words.artistShowsRow && catalogPlays && artistShows == .popular }

    /// CLA-259: the list that the artist row `id` opens and plays: its popular songs with
    /// `artistsOpenPopular`, else its own songs (`id`). CLA-395: offline with downloaded music
    /// only (`downloadedOnly`) its own songs too: the popular songs come from the catalog.
    public func artistList(_ id: String) -> String {
        artistsOpenPopular && !downloadedOnly ? Playlist.popularArtistID(id) : id
    }

    /// The songs that Albums and Cover Flow group into albums: `albumsList`'s, then with
    /// `albumsHaveAll` the `outsideTracks`.
    var albumTracks: [Track] {
        let library = allTracks(in: albumsList)  // CLA-365: the albums are filtered at the end (`makeAlbums`)
        guard albumsHaveAll else { return library }
        // CLA-340: a joined library album's songs show under the outside album (`outsideTracks`).
        let joins = libraryJoins
        return (joins.isEmpty ? library : library.filter { joins[$0.album?.id ?? ""] == nil }) + outsideTracks
    }

    /// CLA-340: the library albums that show as an outside album, by library album ID. Empty
    /// unless Albums and Cover Flow show the playlist songs' albums (`albumsHaveAll`).
    var libraryJoins: [String: LibraryJoin.Join] {
        albumLists.libraryJoins {
            guard albumsHaveAll else { return [:] }
            let outside = playlistOnlyTracks
            guard !outside.isEmpty else { return [:] }  // #1425: nothing to join, so no keys for the whole library
            return LibraryJoin.joins(library: allTracks(in: albumsList), outside: outside)
        }
    }

    /// The All list's songs whose album is not a library album (before any join).
    private var playlistOnlyTracks: [Track] {
        let ids = Set(allTracks(in: albumsList).compactMap { $0.album?.id })
        return albumsAllTracks.filter { $0.album.map { !ids.contains($0.id) } ?? false }
    }

    /// #1340 (Jason, 23:02 and 23:05 JST 12-24): the songs that Albums and Cover Flow group into
    /// the albums from outside the library: the All list, then the Favorite Songs songs that it
    /// does not have (Favorite Songs stays out of the All list, CLA-200). A song in Favorite Songs
    /// and in the library or another playlist has the same ID there, so it is never a second
    /// copy. Only for the albums: Songs, Shuffle Songs, Artists and the queues read the All list.
    /// None before the All list is read, as the playlist songs; a read All list with no songs
    /// still takes them (Codex on #1349: an account whose only songs are in Favorite Songs).
    var albumsAllTracks: [Track] {
        guard !outsideWaits else { return [] }  // #1425
        let all = allTracks(in: Playlist.allSongsID)
        // #1425: Favorite Songs joins when its own covers are in.
        let favorites = coverReads.held.contains(Playlist.likedSongsID) ? [] : allTracks(in: Playlist.likedSongsID)
        guard loadedTracks.contains(Playlist.allSongsID), !favorites.isEmpty else { return all }
        let ids = Set(all.map(\.id))
        return all + favorites.filter { !ids.contains($0.id) }
    }

    /// CLA-250: the songs of the All list (`Playlist.allSongsID`) whose album is not a library
    /// album. A song joins a library album, and is left out here, when the album has the same
    /// name (case and accents aside) and the song's artist is the album's artist or the artist
    /// of one of its library songs, so an album partly in the library is one row, with its
    /// library songs only. Empty until the All list is read.
    var outsideTracks: [Track] { albumLists.outside { makeOutsideTracks() } }

    /// `albumsList`'s songs by album ID (CLA-250: one look-up, not a walk of the list).
    var libraryByAlbum: [String: [Track]] {
        // CLA-365: never filtered offline: a library reread writes album lists from it.
        albumLists.libraryByAlbum { Dictionary(grouping: allTracks(in: albumsList).filter { $0.album != nil }) { $0.album?.id ?? "" } }
    }

    /// `outsideTracks` by album ID.
    var outsideByAlbum: [String: [Track]] {
        albumLists.outsideByAlbum { Dictionary(grouping: outsideTracks.filter { $0.album != nil }) { $0.album?.id ?? "" } }
    }

    private func makeOutsideTracks() -> [Track] {
        let all = albumsAllTracks  // #1340: with the Favorite Songs songs that All does not have
        guard !all.isEmpty else { return [] }
        let library = allTracks(in: albumsList)
        let ids = Set(library.compactMap { $0.album?.id })
        let key = Album.joinKey
        var joins: Set<String> = []
        for track in library {
            guard let album = track.album else { continue }
            joins.insert(key(album.name, track.artist))
            if let artist = album.artist { joins.insert(key(album.name, artist)) }
        }
        // CLA-340: the outside albums that a library album joins keep all their songs.
        let joined = libraryJoins
        let shown = Set(joined.values.map(\.outside))
        var outside = all.filter { track in
            guard let album = track.album, !ids.contains(album.id) else { return false }
            return shown.contains(album.id) || !joins.contains(key(album.name, track.artist))
        }
        guard !joined.isEmpty else { return outside }
        // The joined library album's own songs join them, each song once: a song that the
        // playlist has too (a hold-Center add keeps the playlist's copy) shows as that copy, the
        // one that was on screen and may be playing (CLA-338: the resume spot plays by its ID).
        // Codex on #917: a kept copy with no cover takes the owned song's cover.
        var had: [String: [Track]] = [:], at: [String: [Int]] = [:]
        for (i, track) in outside.enumerated() {
            guard let id = track.album?.id, shown.contains(id) else { continue }
            had[id, default: []].append(track); at[id, default: []].append(i)
        }
        for track in library {
            guard let album = track.album, let join = joined[album.id] else { continue }
            let same = had[join.outside, default: []]
            if let k = same.firstIndex(where: { LibraryJoin.sameSong($0, track) }) {
                let places = at[join.outside, default: []]  // the copies from `outside`, then the songs added here
                if k < places.count, outside[places[k]].coverID == nil {
                    let i = places[k]
                    outside[i].coverID = track.coverID
                    outside[i].largeCoverID = outside[i].largeCoverID ?? track.largeCoverID
                }
                continue
            }
            var song = track
            song.album = Album(id: join.outside, name: same.first?.album?.name ?? album.name, artist: track.artist)
            outside.append(song)
            had[join.outside, default: []].append(song)
        }
        return outside
    }

    /// The name of a song list for its title bar and its row: a playlist, the liked list,
    /// "Songs" (card BN) or an artist. Nil for an unknown ID.
    public func listName(_ id: String) -> String? {
        if id == Playlist.likedSongsID { return likedSongsName }
        if id == Playlist.songsID { return "Songs" }
        if id == Playlist.allSongsID { return "Songs" }  // CLA-223: the Songs setting All
        if let artist = Playlist.popularArtistBase(id) { return listName(artist) }  // CLA-259
        if Playlist.isArtistID(id) { return artistRows.first { $0.id == id }?.name ?? Playlist.outsideArtistName(id) }
        return library.first { $0.id == id }?.name
    }

    /// The track in its playlist, else in `extraTracks`.
    public func track(_ ref: TrackRef) -> Track? {
        allTracks(in: ref.playlist).first { $0.id == ref.track } ?? extraTracks.first { $0.id == ref.track }  // CLA-365: also offline
    }

    /// CLA-170: while the details of the current song are being read, Now Playing keeps the
    /// earlier song's words (empty with none), as the cover keeps the earlier cover. Nil when
    /// the song is known, or its read failed or never ran: then the service name shows.
    /// CLA-170: a read has been silent for `readWait` seconds, so `.tick` must drop it.
    public func readOverdue(at now: Double) -> Bool { readsPending.values.contains { now - $0 >= readWait } }

    public func waitingWords(_ ref: TrackRef) -> NowWords? {
        guard track(ref) == nil, readsPending[ref.track] != nil else { return nil }
        return heldWords ?? NowWords(title: "", artist: "")
    }
}
