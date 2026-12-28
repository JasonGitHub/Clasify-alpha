import Foundation

// CLA-183: Search's parts of the reducer, in their own functions. `reduceAction` is very large,
// and its stack frame in a debug build is near the 512 KB of a macOS test thread.

/// A key on Search. A typed key or Delete clears the selection, as the try page does.
func searchKey(_ s: inout AppState, _ action: Action) {
    guard s.top.screen == .search else { return }
    switch action {
    case .searchType(let c):
        guard Search.types(c), s.searchQuery.count < Search.maxQuery else { return }
        s.searchQuery.append(c)
    case .searchDelete:
        guard !s.searchQuery.isEmpty else { return }
        s.searchQuery.removeLast()
    default: return
    }
    s.searchPicked = false; s.top.sel = 0; s.top.off = 0  // new results: none selected
}

/// What Search's results depend on, before an action.
struct SearchInputs {
    let query: String, library: [Playlist], artists: [Playlist], loadedTracks: Set<String>, open: Bool
    init(_ s: AppState) {
        query = s.searchQuery; library = s.library; artists = s.artists; loadedTracks = s.loadedTracks
        open = s.stack.contains { $0.screen == .search }
    }
}

/// The one place where Search's results follow the query and the library data, while Search
/// is open. The index is made when Search opens and when library data arrives; each key only
/// asks it. A selection past the new end moves to the last row. Leaving Search clears it.
func searchAfter(_ s: inout AppState, _ before: SearchInputs, now: Double) {
    guard s.stack.contains(where: { $0.screen == .search }) else {
        if before.open {
            s.searchResults = []; s.searchQuery = ""; s.searchPicked = false; s.searchIndex = nil
            s.searchBox.value.stale = false  // no `.tick` for a closed Search
        }
        return
    }
    // CTO on #457: the quiet reads bring new data often, so the index is made again at most
    // once a `Search.rebuildWait`. A later change waits for the next action or `.tick`
    // (`AppState.searchIndexDue`). Opening Search makes it at once.
    if before.library != s.library || before.artists != s.artists || before.loadedTracks != s.loadedTracks {
        s.searchBox.value.stale = true
    }
    let rebuild = !before.open || s.searchIndex == nil || s.searchIndexDue(at: now)
    if rebuild {
        s.searchIndex = Search.Index(s)
        s.searchBox.value.builtAt = now; s.searchBox.value.stale = false
    }
    guard rebuild || before.query != s.searchQuery, let index = s.searchIndex else { return }
    let old = s.searchResults
    s.searchResults = index.results(s.searchQuery)
    for f in s.stack.indices where s.stack[f].screen == .search {
        // New data under the same query: the selected row stays on its result when it is still
        // there, also when rows come in above it.
        if s.searchPicked, before.query == s.searchQuery, old.indices.contains(s.stack[f].sel),
            let i = s.searchResults.firstIndex(of: old[s.stack[f].sel]) {
            s.stack[f].sel = i
        }
        s.stack[f].sel = min(s.stack[f].sel, max(s.searchResults.count - 1, 0))
        s.stack[f].off = min(s.stack[f].off, s.stack[f].sel)
    }
    if s.searchResults.isEmpty { s.searchPicked = false }
}

/// CLA-202 (Jason 19:46 JST 12-12, `Features.readAhead`, the phone): after launch, the main
/// lists are read quietly, one at a time (CLA-247: Albums and the playlist list together when
/// Cover Flow shows the playlists), so their first open shows rows at once: Albums, Songs
/// (the merged list with the Songs setting All; CLA-335: it reads together with Albums), the
/// playlist list, the artists. Not each
/// playlist's songs. Each read uses the quiet read path that Search uses (`refreshPlaylists`,
/// `refreshArtists`, `readArtTracks`), with no loading look and no toast; its answer goes in like
/// that path's answer. It waits for setup, the sign-in, the main menu's first screen and the
/// network, and for any other read of the library (a cover read, a quiet reread, Search's read
/// or an open the person started), so it never slows them. A read that fails is skipped: the
/// normal first open still loads the list.
func readAheads(_ s: inout AppState) -> [Effect] {
    guard s.features.readAhead else { return [] }
    let playlists = AppState.readKey(.playlists), artists = AppState.artistsKey
    func inFlight(_ key: String) -> Bool {
        key == playlists || key == artists ? s.refreshing.contains(key) : s.artReads[key] != nil
    }
    func isRead(_ key: String) -> Bool {
        return switch key {
        case playlists: s.playlistsLoaded
        case artists: s.artistsLoaded
        default: s.loadedTracks.contains(key)
        }
    }
    if let key = s.readAheadBox.value.reading, !inFlight(key) {
        s.readAheadBox.value.reading = nil
        if !isRead(key) { s.readAheadBox.value.skipped.insert(key) }
    }
    if let key = s.readAheadBox.value.alongside, !inFlight(key) {  // CLA-335: the launch All read
        s.readAheadBox.value.alongside = nil
        if !isRead(key) { s.readAheadBox.value.skipped.insert(key) }
    }
    guard s.readAheadBox.value.reading == nil, s.setupDone, s.signedIn, !s.offline, s.words.libraryRows,
        s.stack.first?.screen == .main, s.searchBox.value.reading == nil, s.refreshing.isEmpty,
        !s.stack.contains(where: \.loading) else { return [] }
    // CLA-247: when Cover Flow shows the playlists, their list reads before the big Songs read,
    // so a Cover Flow opened soon after launch does not get them late and move by itself.
    let early = s.words.coverFlowPlaylists && s.coverFlowShows == .all
    /// The lists that read together with Albums, each once.
    func withAlbums() -> [Effect] {
        var fx: [Effect] = []
        // CLA-247 (build 36): when Cover Flow shows the playlists, their list reads together with
        // Albums, not after it: the Albums read is one read per album and can take seconds. It is
        // not the read-ahead's `reading` key, so a failed list is tried once more in its turn.
        if early, !isRead(playlists), !inFlight(playlists), !s.readAheadBox.value.skipped.contains(playlists) {
            s.refreshing.insert(playlists)
            fx.append(.refreshPlaylists)
        }
        // CLA-335 (Jason "Ok" 12-15, D): with the Library setting All, the All list reads together
        // with Albums at launch, not after it, so a Cover Flow opened soon after launch gets its
        // outside albums (CLA-250) before it shows. Its own turn later finds it read.
        let all = Playlist.allSongsID
        if s.albumsHaveAll, !isRead(all), !inFlight(all), !s.readAheadBox.value.skipped.contains(all) {
            s.artTok += 1; s.artReads[all] = s.artTok
            s.readAheadBox.value.alongside = all
            s.readAheadBox.value.listWithAll = !fx.isEmpty
            fx.append(.readArtTracks(token: s.artTok, playlist: all))
        }
        return fx
    }
    // #1463: at a real launch the main menu starts the Albums read itself, for its covers, in the
    // step of the sign-in. The lists that read with Albums join that read, once.
    if s.artReads.count == 1, let albums = s.artReads[s.albumsList], albums != s.readAheadBox.value.joined {
        s.readAheadBox.value.joined = albums
        return withAlbums()
    }
    guard s.artReads.isEmpty else { return [] }
    let keys = early ? [s.albumsList, playlists, s.shuffleTarget, artists] : [s.albumsList, s.shuffleTarget, playlists, artists]
    guard let key = keys.first(where: { !isRead($0) && !s.readAheadBox.value.skipped.contains($0) }) else { return [] }
    s.readAheadBox.value.reading = key
    switch key {
    case playlists:
        s.refreshing.insert(key)
        return [.refreshPlaylists]
    case artists:
        s.refreshing.insert(key)
        return [.refreshArtists]
    default:
        s.artTok += 1; s.artReads[key] = s.artTok
        let read = Effect.readArtTracks(token: s.artTok, playlist: key)
        return key == s.albumsList ? [read] + withAlbums() : [read]
    }
}

/// CLA-183: while Search is open, the lists it finds songs in are read quietly, one at a time,
/// with no spinner: first the albums list, then the playlist list, then the artists, then each
/// playlist that is not read yet, in row order. Each read uses a path that already exists, and its answer goes in like that path's answer, so the results
/// follow it. A read that fails is not tried again while Search stays open. Leaving Search
/// starts no new read; one in flight still lands. A sign-out or a service switch clears
/// `artReads` and `refreshing`, so an old answer is dropped there and the next read starts on the new library.
func searchReads(_ s: inout AppState) -> [Effect] {
    let playlists = AppState.readKey(.playlists), artists = AppState.artistsKey
    func inFlight(_ key: String) -> Bool {
        key == playlists || key == artists ? s.refreshing.contains(key) : s.artReads[key] != nil
    }
    func isRead(_ key: String) -> Bool {
        return switch key {
        case playlists: s.playlistsLoaded
        case artists: s.artistsLoaded
        default: s.loadedTracks.contains(key)
        }
    }
    // The last read is done: a list it did not fill is skipped until Search opens again.
    if let key = s.searchBox.value.reading, !inFlight(key) {
        s.searchBox.value.reading = nil
        if !isRead(key) { s.searchBox.value.skipped.insert(key) }
    }
    guard s.stack.contains(where: { $0.screen == .search }) else {
        if !s.searchBox.value.skipped.isEmpty { s.searchBox.value.skipped = [] }
        return []
    }
    // One read at a time: none starts while any other read of the library runs (a cover read,
    // a quiet reread, or an open, which also covers a list that the person opened).
    guard s.searchBox.value.reading == nil, s.signedIn, !s.offline, s.artReads.isEmpty, s.refreshing.isEmpty,
        !s.stack.contains(where: \.loading) else { return [] }
    var keys = [s.albumsList, playlists, artists]  // CLA-195: Spotify's artists come from Liked Songs
    keys += s.library.lazy.filter { !Playlist.isHidden($0.id) }.map(\.id)
    guard let key = keys.first(where: { !isRead($0) && !s.searchBox.value.skipped.contains($0) }) else { return [] }
    s.searchBox.value.reading = key
    switch key {
    case playlists:
        s.refreshing.insert(key)
        return [.refreshPlaylists]
    case artists:
        s.refreshing.insert(key)
        return [.refreshArtists]
    default:
        s.artTok += 1; s.artReads[key] = s.artTok
        return [.readArtTracks(token: s.artTok, playlist: key)]
    }
}
