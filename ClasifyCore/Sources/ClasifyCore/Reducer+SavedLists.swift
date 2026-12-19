import Foundation

/// Saved library lists (Jason "yes do this" 15:34 JST 12-19): the store's part, on the heap
/// (`AppState.savedListsBox`), as Search's.
struct SavedListsState: Equatable, Sendable {
    /// The file came in before the stored login was checked: it shows once signed in.
    var pending: SavedLists?
    /// The lists shown from the file that no read answered yet (`AppState.readKey(.playlists)`
    /// for the playlist list). They count as read for the screens, not for the reads.
    var fromFile: Set<String> = []
    /// The playlists that only the file's playlist list named (no read had them yet).
    var fileOnly: Set<String> = []
    /// Times the file's lists were dropped: the first library read shared no song with them
    /// (another account). The app removes the file when it grows (`SavedListWrites.newAccount`).
    var dropped = 0
}

extension AppState {
    /// Saved lists: the lists shown from the file that no read answered yet.
    public var listsFromFile: Set<String> { savedListsBox.value.fromFile }
    /// Saved lists: how many times the file's lists were dropped as another account's.
    public var savedListsDropped: Int { savedListsBox.value.dropped }
}

extension ReducerRun {
    /// The file's lists came in (`.listsRemembered`).
    @inline(never) mutating func listsRemembered(_ lists: SavedLists) {
        guard s.features.savedLists else { return }
        guard s.signedIn else { s.savedListsBox.value.pending = lists; return }  // after the login check
        applySavedLists(lists)
    }

    /// Signed in with the stored login: the file's lists that waited show now.
    @inline(never) mutating func applyPendingSavedLists() {
        guard let lists = s.savedListsBox.value.pending else { return }
        s.savedListsBox.value.pending = nil
        applySavedLists(lists)
    }

    /// Each saved list goes in only where no read answered it yet. The playlist list from the
    /// file keeps its order (the store's order when it was written), and the lists the store
    /// has already stay as they are. `readAt` stays unset, so every read of today still runs
    /// (`readAheads` takes a file list as not read) and a list on screen reads again when shown.
    private mutating func applySavedLists(_ lists: SavedLists) {
        let restored = lists.restored()
        guard !restored.lists.isEmpty else { return }
        var box = s.savedListsBox.value
        if !s.playlistsLoaded {
            let have = Dictionary(s.library.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let file = Set(restored.lists.map(\.id))
            box.fileOnly = file.subtracting(have.keys)
            s.library = restored.lists.map { p in have[p.id].map { $0.tracks.isEmpty && !s.loadedTracks.contains($0.id) ? p : $0 } ?? p }
                + s.library.filter { !file.contains($0.id) }
            s.playlistsLoaded = true
            box.fromFile.insert(AppState.readKey(.playlists))
        }
        for p in restored.lists where restored.read.contains(p.id) && !s.loadedTracks.contains(p.id) {
            if let i = s.library.firstIndex(where: { $0.id == p.id }) {
                s.library[i].tracks = p.tracks
                s.library[i].trackCount = p.trackCount
            } else if Self.isLibraryList(p.id) {
                s.library.append(p)  // as a quiet read keeps it: not a Playlists row
            } else {
                continue  // the read playlist list does not have it: gone
            }
            s.loadedTracks.insert(p.id)
            box.fromFile.insert(p.id)
        }
        s.savedListsBox.value = box
    }

    /// The library's own lists: they show the account's songs, so their first read tells
    /// whether the file is this account's.
    static func isLibraryList(_ id: String) -> Bool {
        id == Playlist.libraryID || id == Playlist.songsID || id == Playlist.allSongsID || id == Playlist.likedSongsID
    }

    /// A read answered a list shown from the file. When it is one of the library's own lists and
    /// shares no song with the file's copy, the file was another account's: every file list
    /// goes now (only `id` stays, for its answer to go in) and the playlist list reads again.
    mutating func savedListAnswered(_ id: String, _ read: [Track]) {
        var box = s.savedListsBox.value
        box.fromFile.remove(id)
        defer { s.savedListsBox.value = box }
        guard Self.isLibraryList(id), !read.isEmpty, let i = s.library.firstIndex(where: { $0.id == id }) else { return }
        let old = Set(s.library[i].tracks.map(\.id))
        guard !old.isEmpty, old.isDisjoint(with: read.map(\.id)) else { return }
        let listKey = AppState.readKey(.playlists)
        for key in box.fromFile where key != listKey {
            s.loadedTracks.remove(key)
            if let j = s.library.firstIndex(where: { $0.id == key }) { s.library[j].tracks = [] }
        }
        if box.fromFile.contains(listKey) {
            s.library.removeAll { box.fileOnly.contains($0.id) && $0.id != id }
            s.playlistsLoaded = false
            if !s.refreshing.contains(listKey) { s.refreshing.insert(listKey); fx.append(.refreshPlaylists) }
        }
        box.fromFile = []
        box.fileOnly = []
        box.dropped += 1
    }

    /// The playlist list was read: it replaces the file's; file lists that left go with it.
    mutating func savedPlaylistsAnswered() {
        var box = s.savedListsBox.value
        guard !box.fromFile.isEmpty || !box.fileOnly.isEmpty else { return }
        box.fromFile.remove(AppState.readKey(.playlists))
        let kept = Set(s.library.map(\.id))
        box.fromFile = box.fromFile.filter { kept.contains($0) && s.loadedTracks.contains($0) }
        box.fileOnly = []
        s.savedListsBox.value = box
    }
}
